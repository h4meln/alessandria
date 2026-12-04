"""Align a short local recording with the exact ebook excerpt it contains."""
import argparse
import json
from pathlib import Path
import re
import wave

import numpy as np


def force_align(logits, labels, blank=0):
    """CTC Viterbi alignment with free leading and trailing audio."""
    frames = len(logits)
    states = np.full(2 * len(labels) + 1, blank)
    states[1::2] = labels
    skip = np.zeros(len(states), dtype=bool)
    skip[3::2] = states[3::2] != states[1:-2:2]
    score = np.full(len(states), -np.inf)
    score[0] = 0
    trace = np.zeros((frames, len(states)), dtype=np.int8)
    best = (-np.inf, 0, 0)
    for frame, emissions in enumerate(logits):
        advance = np.r_[-np.inf, score[:-1]]
        jump = np.where(skip, np.r_[-np.inf, -np.inf, score[:-2]], -np.inf)
        choices = np.stack((score, advance, jump))
        trace[frame] = choices.argmax(axis=0)
        score = choices.max(axis=0) + emissions[states]
        score[0] = 0
        terminal = len(states) - 2
        if score[terminal] > best[0]:
            best = (score[terminal], frame, terminal)
    if not np.isfinite(best[0]):
        raise ValueError("The clip is too short for the reference text.")
    _, frame, state = best
    spans = [[] for _ in labels]
    while state and frame >= 0:
        if state % 2:
            spans[state // 2].append(frame)
        state -= int(trace[frame, state])
        frame -= 1
    return spans


ITALIAN_ORDINALS = {
    "II": "secondo", "III": "terzo", "IV": "quarto", "VI": "sesto",
    "VII": "settimo", "VIII": "ottavo", "IX": "nono", "XI": "undicesimo",
}


def align_reference(log_probs, vocab, words, reference, origin, separators):
    labels, groups = [], []
    for word in words:
        written = word.group()
        letters = ITALIAN_ORDINALS.get(written, written.lower().replace("\u2019", "'"))
        if any(letter not in vocab for letter in letters):
            raise ValueError(f"Unknown CTC character in {written!r}")
        if labels and separators:
            labels.append(vocab["|"])
        groups.append(range(len(labels), len(labels) + len(letters)))
        labels.extend(vocab[letter] for letter in letters)
    spans = force_align(log_probs, labels, vocab["<pad>"])
    result = []
    for word, group in zip(words, groups):
        if not all(spans[i] for i in group):
            continue
        confidence = float(np.mean([np.exp(log_probs[spans[i], labels[i]].max()) for i in group]))
        if confidence < .42:
            continue
        first = min(spans[group.start])
        last = max(spans[group.stop - 1])
        result.append(dict(
            offset=len(reference[:word.start()].encode("utf-16-le")) // 2,
            endOffset=len(reference[:word.end()].encode("utf-16-le")) // 2,
            start=round(origin + (first * 320 + 200) / 16000, 4),
            end=round(origin + ((last + 1) * 320 + 200) / 16000, 4),
            confidence=round(confidence, 3),
        ))
    return result


def align(model, vocab, waveform, reference, origin=0):
    if len(waveform) < 400:
        raise ValueError("An audio clip of at least 400 samples is required.")
    waveform = (waveform - waveform.mean()) / max(waveform.std(), 1e-7)
    output = model.run(["logits"], {"input_values": waveform[None]})[0][0]
    return align_emissions(output, vocab, reference, origin)


def align_emissions(output, vocab, reference, origin=0):
    """Align frame logits from either a device or desktop model session."""
    words = list(re.finditer(r"[^\W_]+(?:['\u2019-][^\W_]+)*", reference, re.UNICODE))
    if not words or output.ndim != 2 or not output.shape[0]:
        raise ValueError("An ebook excerpt and nonempty emission matrix are required.")
    offset = output - output.max(axis=1, keepdims=True)
    log_probs = offset - np.log(np.exp(offset).sum(axis=1, keepdims=True))
    candidates = []
    for separators in [True, False]:
        try:
            candidates.append(align_reference(log_probs, vocab, words, reference, origin, separators))
        except ValueError:
            continue
    if not candidates:
        raise ValueError("Could not align the ebook excerpt to this clip.")
    # Closely spoken words can have no emitted separator. Compare paths
    # without changing the displayed text or making a second model pass.
    result = max(candidates, key=lambda cues: (
        sum(cue["confidence"] >= .7 for cue in cues), sum(cue["confidence"] for cue in cues)
    ))
    if len(result) < max(5, len(words) * .65):
        raise ValueError("The recording did not confidently match enough of the ebook excerpt.")
    return {"format": "alessandria-ctc-v1", "reference": reference, "cues": result}


def main():
    import onnxruntime as ort

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path)
    parser.add_argument("vocab", type=Path)
    parser.add_argument("audio", type=Path, help="16 kHz mono PCM WAV")
    parser.add_argument("reference", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--origin", type=float, default=0, help="Clip start on the audiobook clock")
    args = parser.parse_args()
    with wave.open(str(args.audio)) as stream:
        if (stream.getframerate(), stream.getnchannels(), stream.getsampwidth()) != (16000, 1, 2):
            parser.error("audio must be 16 kHz mono 16-bit PCM WAV")
        samples = np.frombuffer(stream.readframes(stream.getnframes()), dtype="<i2").astype(np.float32)
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 4
    model = ort.InferenceSession(str(args.model), sess_options=opts, providers=["CPUExecutionProvider"])
    result = align(model, json.loads(args.vocab.read_text(encoding="utf-8")), samples,
                   args.reference.read_text(encoding="utf-8"), args.origin)
    args.output.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")
    print(f"Aligned {len(result['cues'])} words")


if __name__ == "__main__":
    main()

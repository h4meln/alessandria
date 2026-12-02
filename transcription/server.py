"""A Whisper endpoint for Alessandria. Run with uvicorn server:app."""
import asyncio
from functools import lru_cache
from hmac import compare_digest
import os
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Event, Lock

from fastapi import FastAPI, File, Form, Header, HTTPException, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from faster_whisper import BatchedInferencePipeline, WhisperModel

app = FastAPI()
app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv(
        "ALESSANDRIA_ORIGINS",
        "https://alessandria.local,http://localhost:5173,http://127.0.0.1:5173",
    ).split(","),
    allow_methods=["POST"],
    allow_headers=["Authorization"],
)
MODEL_LOCK = Lock()
MAX_AUDIO_MIB = int(os.getenv("ALESSANDRIA_MAX_AUDIO_MIB", "512"))
if MAX_AUDIO_MIB < 1:
    raise ValueError("ALESSANDRIA_MAX_AUDIO_MIB must be positive.")
MAX_SIZE = MAX_AUDIO_MIB * 1024 * 1024
BATCH_SIZE = int(os.getenv("ALESSANDRIA_BATCH_SIZE", "1"))
BEAM_SIZE = int(os.getenv("ALESSANDRIA_BEAM_SIZE", "5"))
if BATCH_SIZE < 1 or BEAM_SIZE < 1:
    raise ValueError("Transcription batch and beam sizes must be positive.")


@lru_cache(maxsize=1)
def whisper():
    return WhisperModel(
        os.getenv("ALESSANDRIA_MODEL", "base"),
        device=os.getenv("ALESSANDRIA_DEVICE", "cpu"),
        compute_type=os.getenv("ALESSANDRIA_COMPUTE", "int8"),
    )


@app.post("/transcribe")
async def transcribe(
    request: Request,
    file: UploadFile = File(...),
    language: str | None = Form(default=None, max_length=8),
    authorization: str | None = Header(default=None),
):
    token = os.getenv("ALESSANDRIA_TOKEN")
    if token and not compare_digest((authorization or "").encode(), ("Bearer " + token).encode()):
        raise HTTPException(401, "Invalid transcription token.")
    if file.size and file.size > MAX_SIZE:
        raise HTTPException(413, f"Audio exceeds the server limit of {MAX_AUDIO_MIB} MiB.")
    cancelled = Event()
    task = asyncio.create_task(asyncio.to_thread(transcribe_audio, file, language, cancelled))
    try:
        while not task.done():
            await asyncio.wait({task}, timeout=.25)
            if not task.done() and await request.is_disconnected():
                cancelled.set()
        return await task
    finally:
        cancelled.set()
        if not task.done():
            try:
                await asyncio.shield(task)
            except Exception:
                pass


def transcribe_audio(file: UploadFile, language: str | None, cancelled: Event):
    with TemporaryDirectory() as folder:
        source = Path(folder) / "audio"
        with source.open("wb") as destination:
            received = 0
            while data := file.file.read(1024 * 1024):
                if cancelled.is_set():
                    raise HTTPException(499, "Transcription stopped.")
                received += len(data)
                if received > MAX_SIZE:
                    raise HTTPException(413, f"Audio exceeds the server limit of {MAX_AUDIO_MIB} MiB.")
                destination.write(data)
        if not received:
            raise HTTPException(422, "No audio was uploaded.")

        while not cancelled.is_set():
            if MODEL_LOCK.acquire(timeout=.2):
                break
        else:
            raise HTTPException(499, "Transcription stopped.")

        try:
            if cancelled.is_set():
                raise HTTPException(499, "Transcription stopped.")
            return transcribe_path(source, language, cancelled)
        finally:
            MODEL_LOCK.release()

def transcribe_path(source: Path, language: str | None, cancelled: Event):
    options = dict(
        language=language or None, word_timestamps=True, vad_filter=True, beam_size=BEAM_SIZE
    )
    model = whisper()
    if BATCH_SIZE > 1:
        pipeline = BatchedInferencePipeline(model=model)
        segments, info = pipeline.transcribe(str(source), batch_size=BATCH_SIZE, **options)
    else:
        segments, info = model.transcribe(str(source), **options)
    transcript = []
    try:
        for segment in segments:
            if cancelled.is_set():
                raise HTTPException(499, "Transcription stopped.")
            transcript.append({
                "start": segment.start,
                "end": segment.end,
                "text": segment.text.strip(),
                "words": [
                    {"start": word.start, "end": word.end, "text": word.word.strip()}
                    for word in (segment.words or [])
                ],
            })
    finally:
        segments.close()
    return {"language": info.language, "duration": info.duration, "segments": transcript}


if __name__ == "__main__":
    import argparse
    import json
    from time import perf_counter

    parser = argparse.ArgumentParser(description="Transcribe a local audiobook for Alessandria")
    parser.add_argument("audio", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--language", help="Speech language code, such as it")
    arguments = parser.parse_args()
    if not arguments.audio.is_file():
        parser.error("audio must be a readable file")
    started = perf_counter()
    result = transcribe_path(arguments.audio, arguments.language, Event())
    with arguments.output.open("x", encoding="utf-8") as destination:
        json.dump(result, destination, ensure_ascii=False)
    elapsed = perf_counter() - started
    print(f"{result['duration']:.1f} audio seconds in {elapsed:.1f} seconds "
          f"({result['duration'] / elapsed:.1f}x realtime)")

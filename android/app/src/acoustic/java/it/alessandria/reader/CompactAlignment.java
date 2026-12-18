package it.alessandria.reader;

import ai.onnxruntime.OnnxTensor;
import ai.onnxruntime.OrtEnvironment;
import ai.onnxruntime.OrtSession;
import java.io.File;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/** One short, single-threaded pass. No model or audio is retained after the call. */
public final class CompactAlignment {
    public static List<Map<String,Object>> align(File model, byte[] pcm, double origin, String text,
            boolean locate, Runnable yieldToPlayback)
            throws Exception {
        int n = pcm.length / 2;
        if (n < 16000 || n > 25 * 16000) return java.util.Collections.emptyList();
        var input = ByteBuffer.wrap(pcm).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer();
        OrtEnvironment env = OrtEnvironment.getEnvironment();
        float[][] scores;
        try (var opts = new OrtSession.SessionOptions()) {
            opts.setIntraOpNumThreads(1);
            opts.setInterOpNumThreads(1);
            opts.setCPUArenaAllocator(false);
            opts.setMemoryPatternOptimization(false);
            opts.addConfigEntry("session.disable_prepacking", "1");
            try (var session = env.createSession(model.getAbsolutePath(), opts)) {
                // Inference scratch space grows quickly with the input length.
                // Keep 200 ms of context on each side, then splice on the
                // original 20 ms clock. Never resample a cut independently.
                final int stride = 320, block = 60, overlap = 10;
                int frames = n / stride - 1;
                scores = new float[frames][];
                var values = ByteBuffer.allocateDirect((block + 2 * overlap) * stride * 4)
                        .order(ByteOrder.nativeOrder()).asFloatBuffer();
                for (int first = 0; first < frames; first += block) {
                    yieldToPlayback.run();
                    int from = Math.max(0, first - overlap);
                    int stop = Math.min(frames, first + block);
                    int length = Math.min(n, (stop + overlap) * stride) - from * stride;
                    values.clear();
                    input.position(from * stride);
                    for (int i = 0; i < length; i++) values.put(input.get() / 32768f);
                    values.flip();
                    try (var audio = OnnxTensor.createTensor(env, values, new long[]{1,length});
                         var size = OnnxTensor.createTensor(env, new long[]{length})) {
                        var inputs = new HashMap<String,OnnxTensor>();
                        inputs.put("waveform", audio);
                        inputs.put("lengths", size);
                        try (var out = session.run(inputs)) {
                            float[][] slice = ((float[][][]) out.get(0).getValue())[0];
                            System.arraycopy(slice, first - from, scores, first, stop - first);
                        }
                    }
                }
            }
        }
        var result = new ArrayList<Map<String,Object>>();
        int ms = (int)Math.round(origin * 1000);
        var cues = locate ? TextAlignment.locate(scores, ms, text) : TextAlignment.align(scores, ms, text);
        for (var cue : cues) {
            Map<String,Object> row = new HashMap<>();
            row.put("offset", cue.offset());
            row.put("word", cue.word());
            row.put("start", cue.startMs() / 1000.0);
            row.put("end", cue.endMs() / 1000.0);
            result.add(row);
        }
        if (locate && !result.isEmpty()) {
            var quiet = pauses(input, origin);
            if (!quiet.isEmpty()) result.get(0).put("pauses", quiet);
        }
        return result;
    }

    // Reuse the decoded mono clip. Keep only the edges of sustained quiet,
    // never PCM or model outputs. Exclude silence cut by a window boundary.
    static List<List<Double>> pauses(java.nio.ShortBuffer input, double origin) {
        final int frame = 320; // 20 ms at 16 kHz
        int peak = 0, quiet = -1;
        for (int i = 0; i < input.limit(); i++)
            peak = Math.max(peak, Math.abs((int)input.get(i)));
        double floor = Math.max(33, peak * .015);
        var result = new ArrayList<List<Double>>();
        for (int i = 0; i + frame <= input.limit(); i += frame) {
            long power = 0;
            for (int j = i; j < i + frame; j++) {
                int sample = input.get(j);
                power += (long)sample * sample;
            }
            if (power < frame * floor * floor) {
                if (quiet < 0) quiet = i;
            } else {
                if (quiet > 0 && i - quiet >= 20 * frame)
                    result.add(java.util.Arrays.asList(origin + quiet / 16000.0, origin + i / 16000.0));
                quiet = -1;
            }
        }
        return result;
    }
}

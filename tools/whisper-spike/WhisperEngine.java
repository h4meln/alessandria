package it.alessandria.reader;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.file.Files;
import java.nio.file.Paths;

// Isolated app_process entry point. Uses the same JNI symbols as the Android reader.
public final class WhisperEngine {
    static final class Native {
        static native long load(String model, boolean gpu);
        static native byte[] infer(long context, float[] samples, int count, String language, int threads);
        static native void release(long context);
    }
    public static void main(String[] args) throws Exception {
        String dir = args[0];
        System.load(dir + "/libalessandria_whisper.so");
        ByteBuffer pcm = ByteBuffer.wrap(Files.readAllBytes(Paths.get(dir, "fixture.pcm"))).order(ByteOrder.LITTLE_ENDIAN);
        float[] samples = new float[pcm.remaining() / 2];
        for (int i = 0; i < samples.length; i++) samples[i] = pcm.getShort() / 32768f;
        Thread worker = new Thread(() -> {
            long start = System.nanoTime();
            long handle = Native.load(dir + "/model.bin", Boolean.parseBoolean(args[1]));
            long loaded = System.nanoTime();
            try {
                byte[] output = Native.infer(handle, samples, samples.length, "en", 4);
                double elapsed = (System.nanoTime() - loaded) / 1e9;
                System.out.printf(java.util.Locale.ROOT, "load_s=%.3f infer_s=%.3f audio_s=%.3f rtf=%.3f%n",
                    (loaded-start)/1e9, elapsed, samples.length/16000.0, elapsed*16000/samples.length);
                System.out.println(new String(output, java.nio.charset.StandardCharsets.UTF_8));
            } finally { Native.release(handle); }
        });
        worker.start();
        worker.join();
        for (String line : Files.readAllLines(Paths.get("/proc/self/status")))
            if (line.startsWith("VmHWM:")) System.out.println(line);
    }
}

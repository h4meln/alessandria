package it.alessandria.reader;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.lang.reflect.*;
import java.util.Arrays;

/** Compare the production MP3 recovery path to PCM decoded from sample zero. */
public final class ResumePcmProbe {
    private static byte[] capture(File audio, long sample, WhisperCheckpoint checkpoint, boolean targeted) throws Exception {
        Class<?> type = Class.forName("it.alessandria.reader.WhisperEngine$SegmentWindow");
        Constructor<?> ctor = type.getDeclaredConstructors()[0];
        ctor.setAccessible(true);
        ByteArrayOutputStream pcm = new ByteArrayOutputStream();
        WhisperEngine.Progress progress = ignored -> { if (!targeted && pcm.size() > 0) throw new IOException("captured"); };
        Object window = ctor.newInstance(0L, "", 1, progress, (java.util.function.Consumer<org.json.JSONObject>) s -> {}, checkpoint);
        for (String name : new String[]{"replay","processed","clipPcm"}) {
            Field field = type.getDeclaredField(name);
            field.setAccessible(true);
            field.set(window, name.equals("clipPcm") ? pcm : targeted ? 0L : sample);
        }
        Method decode = WhisperEngine.class.getDeclaredMethod("decode", File.class, android.content.Context.class,
            android.net.Uri.class, type, double.class, double.class, int.class);
        decode.setAccessible(true);
        try { decode.invoke(null, audio, null, null, window, Double.NaN, targeted ? sample/16000.0+12 : Double.NaN, 24); }
        catch (InvocationTargetException e) { if (!"captured".equals(e.getCause().getMessage())) throw e; }
        if (targeted) {
            Method flush = type.getDeclaredMethod("flush");
            flush.setAccessible(true);
            flush.invoke(window);
            Field origin = type.getDeclaredField("origin");
            origin.setAccessible(true);
            if (Math.abs(origin.getDouble(window)-sample/16000.0)>.001) throw new AssertionError("Incorrect target origin");
        }
        if (pcm.size() == 0) throw new AssertionError("No samples returned");
        return pcm.toByteArray();
    }
    public static void main(String[] args) throws Exception {
        File audio = new File(args[0]);
        long sample = Long.parseLong(args[1]) * 16000;
        File path = File.createTempFile("clock-", ".jsonl", new File(args[2]));
        try (WhisperCheckpoint checkpoint = new WhisperCheckpoint(path, audio.length(), "")) {
            byte[] sequential = capture(audio, sample, null, false);
            byte[] resumed = capture(audio, sample, checkpoint, false);
            byte[] clip = capture(audio,sample,null,true);
            // The Android codec pads its last output frame when it receives EOS.
            // Compare all earlier samples against uninterrupted decoding.
            int interior = clip.length - 2 * 16000 / 25;
            if (clip.length < 23*32000 || sequential.length < interior ||
                    !Arrays.equals(clip, 0, interior, sequential, 0, interior))
                throw new AssertionError("Targeted window differs from the sequential audio clock");
            if (!Arrays.equals(sequential, resumed)) {
                if (args.length > 3 && args[3].equals("diagnose")) {
                    java.nio.file.Files.write(new File(args[2], "sequential.pcm").toPath(), sequential);
                    java.nio.file.Files.write(new File(args[2], "resumed.pcm").toPath(), resumed);
                }
                throw new AssertionError("Recovered PCM differs from sequential decoding");
            }
            System.out.println("PCM matches at " + args[1] + " seconds: " + resumed.length / 2 + " samples");
        } finally { path.delete(); }
    }
}

package it.alessandria.reader;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.lang.reflect.*;
import java.util.Arrays;

/** Compare the production MP3 recovery path to PCM decoded from sample zero. */
public final class ResumePcmProbe {
    private static byte[] capture(File audio, long sample, WhisperCheckpoint checkpoint) throws Exception {
        Class<?> type = Class.forName("it.alessandria.reader.WhisperEngine$SegmentWindow");
        Constructor<?> ctor = type.getDeclaredConstructors()[0];
        ctor.setAccessible(true);
        ByteArrayOutputStream pcm = new ByteArrayOutputStream();
        WhisperEngine.Progress progress = ignored -> { if (pcm.size() > 0) throw new IOException("captured"); };
        Object window = ctor.newInstance(0L, "", 1, progress, (java.util.function.Consumer<org.json.JSONObject>) s -> {}, checkpoint);
        for (String name : new String[]{"replay","processed","clipPcm"}) {
            Field field = type.getDeclaredField(name);
            field.setAccessible(true);
            field.set(window, name.equals("clipPcm") ? pcm : sample);
        }
        Method decode = WhisperEngine.class.getDeclaredMethod("decode", File.class, android.content.Context.class,
            android.net.Uri.class, type, double.class, double.class, int.class);
        decode.setAccessible(true);
        try { decode.invoke(null, audio, null, null, window, Double.NaN, Double.NaN, 0); }
        catch (InvocationTargetException e) { if (!"captured".equals(e.getCause().getMessage())) throw e; }
        if (pcm.size() == 0) throw new AssertionError("No samples returned");
        return pcm.toByteArray();
    }
    public static void main(String[] args) throws Exception {
        File audio = new File(args[0]);
        long sample = Long.parseLong(args[1]) * 16000;
        File path = File.createTempFile("clock-", ".jsonl", new File(args[2]));
        try (WhisperCheckpoint checkpoint = new WhisperCheckpoint(path, audio.length(), "")) {
            byte[] sequential = capture(audio, sample, null);
            byte[] resumed = capture(audio, sample, checkpoint);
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

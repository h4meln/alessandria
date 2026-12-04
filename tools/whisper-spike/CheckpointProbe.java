package it.alessandria.reader;

import android.content.Context;
import android.content.ContextWrapper;
import java.io.File;
import java.io.IOException;
import org.json.JSONArray;
import org.json.JSONObject;

/** Run in a separate app_process with the production reader APK on its classpath. */
public final class CheckpointProbe {
    public static void main(String[] args) throws Exception {
        File directory = new File(args[0]);
        Context context = new ContextWrapper(null) {
            @Override public File getFilesDir() { return directory; }
            @Override public Object getSystemService(String name) { return null; }
        };
        File audio = new File(directory, "stereo.wav");
        File checkpoint = File.createTempFile("recovery-", ".jsonl", directory);
        try {
            try {
                WhisperEngine.transcribe(context, audio, null, checkpoint, "en", false, 2, percent -> {
                    if (percent >= 25) throw new IOException("test interruption");
                }, ignored -> {}, handle -> false);
                throw new AssertionError("Expected the test interruption");
            } catch (IOException expected) {
                if (!"test interruption".equals(expected.getMessage())) throw expected;
            }
            JSONArray preview = new JSONArray();
            JSONObject result = WhisperEngine.transcribe(context, audio, null, checkpoint, "en", false, 2,
                ignored -> {}, preview::put, handle -> false);
            JSONArray segments = result.getJSONArray("segments");
            if (segments.length() < 2 || !segments.toString().equals(preview.toString()))
                throw new AssertionError("The preview must contain each saved or new segment once");
            double previous = 0;
            for (int i = 0; i < segments.length(); i++) {
                JSONObject segment = segments.getJSONObject(i);
                if (segment.getDouble("start") < previous || segment.getDouble("end") < segment.getDouble("start"))
                    throw new AssertionError("Unordered segments");
                previous = segment.getDouble("end");
            }
            if (previous < 28 || previous > 41) throw new AssertionError("Missing tail of fixture: " + previous);
            System.out.println("Resumed to EOF; segments=" + segments.length() + " finalSpeechEnd=" + previous);
        } finally { checkpoint.delete(); }
    }
}

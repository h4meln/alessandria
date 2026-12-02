package it.alessandria.reader;

import org.json.JSONArray;
import org.json.JSONObject;
import java.io.File;
import java.io.IOException;
import java.io.RandomAccessFile;
import java.nio.charset.StandardCharsets;

final class WhisperCheckpoint implements AutoCloseable {
    private final RandomAccessFile file;
    final JSONArray segments = new JSONArray();
    long samples;

    WhisperCheckpoint(File path, long length, String language) throws Exception {
        file = new RandomAccessFile(path, "rw");
        String identity = "1:" + length + ":" + language;
        try {
            long lengthOnDisk = file.length();
            boolean terminated = false;
            if (lengthOnDisk > 0) {
                file.seek(lengthOnDisk - 1);
                terminated = file.read() == '\n';
                file.seek(0);
            }
            if (!identity.equals(file.readLine()) || (!terminated && file.getFilePointer() == lengthOnDisk)) {
                file.setLength(0);
                file.seek(0);
                file.write((identity + "\n").getBytes(StandardCharsets.UTF_8));
                file.getFD().sync();
                return;
            }
            long valid = file.getFilePointer();
            String line;
            while ((line = file.readLine()) != null) {
                if (!terminated && file.getFilePointer() == lengthOnDisk) break;
                try {
                    JSONObject chunk = new JSONObject(new String(line.getBytes(StandardCharsets.ISO_8859_1), StandardCharsets.UTF_8));
                    long end = chunk.getLong("samples");
                    if (end <= samples) break;
                    JSONArray batch = chunk.getJSONArray("segments");
                    for (int i = 0; i < batch.length(); i++) segments.put(batch.getJSONObject(i));
                    samples = end;
                    valid = file.getFilePointer();
                } catch (org.json.JSONException interrupted) { break; }
            }
            file.setLength(valid);
            file.seek(valid);
        } catch (Exception error) {
            file.close();
            throw error;
        }
    }

    void append(long end, JSONArray batch) throws Exception {
        String line = new JSONObject().put("samples", end).put("segments", batch).toString() + "\n";
        file.write(line.getBytes(StandardCharsets.UTF_8));
        file.getFD().sync();
    }

    @Override public void close() throws IOException { file.close(); }
}

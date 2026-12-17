package it.alessandria.reader;

import java.io.BufferedInputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.net.URL;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;
import java.security.MessageDigest;
import javax.net.ssl.HttpsURLConnection;

/** Optional CavaAlign v1 weights (Cava Reader, AGPL-3.0). No recordings or
 * reading data are sent to the model host. Only an explicit install uses HTTP. */
final class AlignmentPack {
    static final int SIZE = 16_020_441;
    private static final String SOURCE = "https://huggingface.co/cava-reader/cavaalign-v1/resolve/"
            + "8f8b0fafe5800d4d259feaf4af16eb7efd2a3d66/cavaalign.onnx";
    private static final String SHA256 = "79b0aeafd305ba663a399251e61b3f98be608f16edefa40b73b6e67eddc548be";

    static File file(File dir) { return new File(dir, "cavaalign-v1.onnx"); }

    static synchronized boolean install(File dir) throws Exception {
        Class.forName("it.alessandria.reader.CompactAlignment", false, AlignmentPack.class.getClassLoader());
        File target = file(dir);
        File tmp = new File(dir, "cavaalign-v1.part");
        HttpsURLConnection connection = (HttpsURLConnection) new URL(SOURCE).openConnection();
        try {
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(30000);
            connection.setUseCaches(false);
            if (connection.getResponseCode() != 200) throw new IOException("Model unavailable");
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            int size = 0;
            try (var in = new BufferedInputStream(connection.getInputStream());
                 var out = new FileOutputStream(tmp)) {
                byte[] buffer = new byte[32768];
                for (int n; (n = in.read(buffer)) != -1;) {
                    size += n;
                    if (size > SIZE) throw new IOException("Unexpected model size");
                    digest.update(buffer, 0, n);
                    out.write(buffer, 0, n);
                }
            }
            String hash = String.format(java.util.Locale.ROOT, "%064x", new java.math.BigInteger(1, digest.digest()));
            if (size != SIZE || !SHA256.equals(hash)) throw new IOException("Model verification failed");
            Files.move(tmp.toPath(), target.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
            return true;
        } finally {
            connection.disconnect();
            tmp.delete();
        }
    }

    static synchronized boolean remove(File dir) throws IOException {
        Files.deleteIfExists(file(dir).toPath());
        return true;
    }
}

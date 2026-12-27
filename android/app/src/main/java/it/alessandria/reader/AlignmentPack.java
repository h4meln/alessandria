package it.alessandria.reader;

import java.io.File;
import java.io.IOException;
import java.nio.file.Files;

/** Access existing CavaAlign v1 weights from earlier releases (Cava Reader, AGPL-3.0). */
final class AlignmentPack {
    static final int SIZE = 16_020_441;

    static File file(File dir) { return new File(dir, "cavaalign-v1.onnx"); }

    static synchronized boolean remove(File dir) throws IOException {
        Files.deleteIfExists(file(dir).toPath());
        return true;
    }
}

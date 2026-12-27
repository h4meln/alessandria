package it.alessandria.reader;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/** Bounded, read-only ISO BMFF index lookup. Skip media payloads, including large mdat boxes. */
final class AudioChapters {
    interface Source { int read(byte[] dst, long offset) throws IOException; }
    private final Source file;
    private final long length;
    private int budget = 8192;
    private static final int LIMIT = 2048;

    private AudioChapters(long size, Source source) { length = size; file = source; }
    private record Box(String name, long pos, long end) {}

    static List<Map<String,Object>> read(long size, Source source) {
        try {
            if (size > 8) return new AudioChapters(size, source).index();
        } catch (IOException | RuntimeException ignored) {
            // An unsupported or damaged index must never disable audio playback.
        }
        return List.of();
    }
    private ByteBuffer bytes(long p, int n) throws IOException {
        if (--budget < 0 || p < 0 || n < 0 || n > 131072 || p > length - n) throw new IOException();
        byte[] array = new byte[n];
        if (file.read(array, p) != n) throw new IOException();
        return ByteBuffer.wrap(array);
    }
    private List<Box> all(Box parent, String wanted) throws IOException {
        List<Box> result = new ArrayList<>();
        long pos = parent.pos;
        while (parent.end - pos >= 8) {
            ByteBuffer h = bytes(pos, 8);
            long n = Integer.toUnsignedLong(h.getInt());
            String name = new String(h.array(), 4, 4, StandardCharsets.ISO_8859_1);
            int header = 8;
            if (n == 1) { n = bytes(pos + 8, 8).getLong(); header = 16; }
            else if (n == 0) n = parent.end - pos;
            if (n < header || n > parent.end - pos) throw new IOException();
            if (wanted.equals(name)) result.add(new Box(name, pos + header, pos + n));
            pos += n;
        }
        return result;
    }
    private Box child(Box root, String... names) throws IOException {
        for (String name : names) {
            if (root == null) return null;
            List<Box> matches = all(root, name);
            root = matches.isEmpty() ? null : matches.get(0);
        }
        return root;
    }
    private ByteBuffer payload(Box b) throws IOException {
        if (b == null || b.end - b.pos > 131072) throw new IOException();
        return bytes(b.pos, (int) (b.end - b.pos));
    }
    private List<Map<String,Object>> index() throws IOException {
        Box movie = child(new Box("", 0, length), "moov");
        if (movie == null) return List.of();
        Box nero = child(movie, "udta", "chpl");
        if (nero != null) {
            try {
                ByteBuffer b = payload(nero);
                b.position(b.get(0) == 1 ? 8 : 4);
                int count = b.get() & 255;
                List<Map<String,Object>> list = new ArrayList<>();
                long before = -1;
                for (int i = 0; i < count; i++) {
                    long pos = b.getLong();
                    if (pos <= before) throw new IOException();
                    before = pos;
                    byte[] title = new byte[b.get() & 255];
                    b.get(title);
                    list.add(Map.of("start", pos / 10000000d, "title", new String(title, StandardCharsets.UTF_8)));
                }
                if (!list.isEmpty() && count < 255) return list;
                if (count == 255) {
                    try {
                        var full = quickTime(movie);
                        if (full.size() > count) return full;
                    } catch (IOException | RuntimeException ignored) {}
                    return list;
                }
            } catch (IOException | RuntimeException ignored) {}
        }
        return quickTime(movie);
    }
    // A QuickTime chapter track is identified by tref/chap, never by assuming that
    // every subtitle track represents chapter titles. Map samples to their chunk offsets.
    private List<Map<String,Object>> quickTime(Box movie) throws IOException {
        var tracks = all(movie, "trak");
        int ref = 0;
        for (Box track : tracks) {
            Box chap = child(track, "tref", "chap");
            if (chap != null) { ref = payload(chap).getInt(); break; }
        }
        if (ref == 0) return List.of();
        for (Box track : tracks) {
            ByteBuffer tk = payload(child(track, "tkhd"));
            if (tk.getInt(tk.get(0) == 1 ? 20 : 12) != ref) continue;
            ByteBuffer md = payload(child(track, "mdia", "mdhd"));
            long scale = Integer.toUnsignedLong(md.getInt(md.get(0) == 1 ? 20 : 12));
            if (scale == 0) return List.of();
            Box table = child(track, "mdia", "minf", "stbl");
            ByteBuffer times = payload(child(table, "stts"));
            ByteBuffer sizes = payload(child(table, "stsz"));
            ByteBuffer map = payload(child(table, "stsc"));
            Box offsets = child(table, "stco");
            boolean wide = offsets == null;
            ByteBuffer chunks = payload(wide ? child(table,"co64") : offsets);
            int count = sizes.getInt(8), fixed = sizes.getInt(4);
            if (count < 1 || count > LIMIT || map.getInt(8) != 1) return List.of();
            int entry = 0, chunk = 0, left = 0, run = 0, t = 0;
            long time = 0, delta = 0, pos = 0;
            List<Map<String,Object>> list = new ArrayList<>();
            for (int i = 0; i < count; i++) {
                if (left == 0) {
                    if (++chunk > chunks.getInt(4)) throw new IOException();
                    if (entry + 1 < map.getInt(4) && map.getInt(20 + 12 * entry) == chunk) entry++;
                    left = map.getInt(12 + entry * 12);
                    pos = wide ? chunks.getLong(8 * chunk) : Integer.toUnsignedLong(chunks.getInt(4 + 4 * chunk));
                }
                if (run == 0) {
                    if (t >= times.getInt(4)) throw new IOException();
                    run = times.getInt(8 + 8*t);
                    delta = Integer.toUnsignedLong(times.getInt(12 + 8*t++));
                }
                int size = fixed != 0 ? fixed : sizes.getInt(12 + i*4);
                if (size < 2 || run < 1 || left < 1 || delta == 0) throw new IOException();
                int n = bytes(pos, 2).getShort() & 65535;
                if (n > size-2 || n > 2048) throw new IOException();
                byte[] text = bytes(pos + 2, n).array();
                String title = new String(text, n >= 2 && text[0] == -2 && text[1] == -1
                    ? StandardCharsets.UTF_16 : StandardCharsets.UTF_8);
                list.add(Map.of("start", (double) time / scale, "title", title));
                pos += size; left--; run--; time += delta;
            }
            return list;
        }
        return List.of();
    }
}

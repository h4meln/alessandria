package it.alessandria.reader;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.util.Arrays;

/** Sparse byte offsets for seekable MPEG Layer III files. No audio is cached.
 * The extractor's first packet defines time zero, including any Xing skip.
 * Reject discontinuous frame streams instead of relying on the average bitrate.
 */
final class Mp3FrameIndex {
    static final int STEP = 1024;
    private static final int[] MPEG1 = {0,32,40,48,56,64,80,96,112,128,160,192,224,256,320,0};
    private static final int[] MPEG2 = {0,8,16,24,32,40,48,56,64,80,96,112,128,144,160,0};
    private static final int[] RATES = {44100,48000,32000};
    private final String key;
    private final int rate;
    private final long[] offsets;
    private final int count;
    private static volatile Mp3FrameIndex recent;

    interface Check { void run() throws IOException; }
    record Position(long offset, long samples, byte[] prefix) {}

    private Mp3FrameIndex(String key, int rate, long[] offsets, int count) {
        this.key = key;
        this.rate = rate;
        this.offsets = offsets;
        this.count = count;
    }

    private static int frameBytes(int h, int rate) {
        int version = (h >>> 19) & 3, ri = (h >>> 10) & 3, bi = (h >>> 12) & 15;
        if ((h & 0xffe60000) != 0xffe20000 || version == 1 || ri == 3 || bi == 0 || bi == 15)
            return -1;
        if (rate != (RATES[ri] >> (version == 3 ? 0 : version == 2 ? 1 : 2))) return -1;
        int bytes = version == 3 ? 144000 * MPEG1[bi] / rate : 72000 * MPEG2[bi] / rate;
        return bytes + ((h >>> 9) & 1);
    }

    // On long CBR files Android can seek through the Info frame's 8-bit
    // table, then report the requested time even when it decoded minutes
    // away. Only present a raw frame range if the Info counts, frame headers
    // and constant rate agree. Leave Xing/VBR and uncertain inputs alone.
    record AudioRange(long offset, long length) {}
    interface ReadAt { int read(byte[] dst, long offset) throws IOException; }

    private static long firstFrame(ByteBuffer header) {
        if ((header.getInt(0) >>> 8) != 0x494433) return 0;
        int length = 0;
        for (int j = 6; j < 10; j++) {
            if (header.get(j) < 0) return -1;
            length = length * 128 + header.get(j);
        }
        return length + 10L;
    }

    static AudioRange linearAudio(long size, ReadAt input) throws IOException {
        if (size < 4096) return null;
        byte[] header = new byte[10];
        if (input.read(header, 0) != header.length) return null;
        long first = firstFrame(ByteBuffer.wrap(header));
        if (first < 0 || first > size - 4096) return null;
        byte[] window = new byte[4096];
        if (input.read(window, first) != window.length) return null;
        ByteBuffer b = ByteBuffer.wrap(window);
        int h = b.getInt(0);
        int version = (h >>> 19) & 3, ri = (h >>> 10) & 3, bi = (h >>> 12) & 15;
        if (ri == 3) return null;
        int rate = RATES[ri] >> (version == 3 ? 0 : version == 2 ? 1 : 2);
        int skip = frameBytes(h, rate);
        boolean mono = ((h >>> 6) & 3) == 3;
        int info = 4 + (version == 3 ? (mono ? 17 : 32) : (mono ? 9 : 17));
        if (skip < info + 116 || b.getInt(info) != 0x496e666f ||
                (b.getInt(info + 4) & 7) != 7) return null;
        long frames = Integer.toUnsignedLong(b.getInt(info + 8));
        long bytes = Integer.toUnsignedLong(b.getInt(info + 12));
        long audio = bytes - skip;
        if (frames < 3 || audio <= 0 || bytes > size - first) return null;
        long numerator = version == 3 ? 144000L * MPEG1[bi] : 72000L * MPEG2[bi];
        if (Math.abs(audio * rate - frames * numerator) > 2L * rate) return null;
        int at = skip;
        for (int j = 0; j < 3; j++) {
            if (at + 4 > window.length) return null;
            int next = b.getInt(at);
            // Same MPEG version, layer, bitrate and frequency. Padding varies.
            if (((next ^ h) & 0xfffefc00) != 0) return null;
            int length = frameBytes(next, rate);
            if (length <= 0) return null;
            at += length;
        }
        return new AudioRange(first + skip, audio);
    }

    static Position find(FileChannel input, String key, int rate, int wanted,
                         byte[] firstPacket, Check check) throws IOException {
        if (wanted < 1 || wanted > STEP * 32768 || firstPacket.length < 24) return null;
        final long size = input.size();
        var buf = ByteBuffer.allocate(96 * 1024);
        if (input.read(buf, 0) < 10) return null;
        long first = firstFrame(buf);
        if (first < 0) return null;
        // Verify the exact same start frame as MediaExtractor. Some files
        // have a metadata frame which Android omits from the sample clock.
        buf.clear();
        if (input.read(buf, first) < 4096) return null;
        int skip = 0;
        if (!matches(buf, 0, firstPacket)) {
            skip = frameBytes(buf.getInt(0),rate);
            if (skip < 0 || !matches(buf, skip, firstPacket)) return null;
        }
        first += skip;
        var cached = recent;
        int limit = wanted / STEP + 1;
        long[] offsets = new long[limit];
        offsets[0] = first;
        int count = 1;
        if (cached != null && cached.rate == rate && cached.key.equals(key) &&
                cached.offsets[0] == first) {
            count = Math.min(limit,cached.count);
            System.arraycopy(cached.offsets,0,offsets,0,count);
        }
        int frame = (count - 1) * STEP;
        long pos = offsets[count - 1], base = -1;
        while (frame <= wanted) {
            if (base < 0 || pos - base + 24 > buf.limit()) {
                check.run();
                base = pos;
                buf.clear();
                if (input.read(buf,base) < 24) return null;
                buf.flip();
            }
            int at = (int)(pos-base);
            int bytes = frameBytes(buf.getInt(at),rate);
            if (bytes < 24 || pos+bytes > size) return null;
            if (frame == wanted) {
                if (cached == null || !cached.key.equals(key) || count > cached.count)
                    recent = new Mp3FrameIndex(key,rate,offsets,count);
                return new Position(pos,(long)frame*(rate>=32000?1152:576),
                        Arrays.copyOfRange(buf.array(),at,at+24));
            }
            frame++;
            pos += bytes;
            if (frame % STEP == 0) offsets[count++] = pos;
        }
        return null;
    }

    private static boolean matches(ByteBuffer buf,int start,byte[] prefix) {
        if (start + prefix.length > buf.position()) return false;
        for (int j=0;j<prefix.length;j++) if(buf.get(start+j)!=prefix[j]) return false;
        return true;
    }
}

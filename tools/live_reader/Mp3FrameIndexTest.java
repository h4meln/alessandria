package it.alessandria.reader;

import java.io.RandomAccessFile;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;

/** Artificial variable-rate Layer III packets. No decoder or private media needed. */
public final class Mp3FrameIndexTest {
    private static void require(boolean value) {
        if (!value) throw new AssertionError();
    }
    private static void linearPlayback() throws Exception {
        // MPEG-2 stereo, 128 kbit/s. A common Info tag encodes one
        // hundred coarse offsets even for a many-hour recording.
        byte[] data = new byte[5000];
        var b = java.nio.ByteBuffer.wrap(data);
        b.put(new byte[]{73,68,51,3,0,0,0,0,0,2,0,0});
        int first = 12, skip = 417, info = first + 21, h = 0xfff3c000;
        int frames = 1000000, bytes = skip + (int)(frames * 72000L * 128 / 22050);
        b.putInt(first, h);
        b.position(info);
        b.putInt(0x496e666f).putInt(15).putInt(frames).putInt(bytes);
        int start = first + skip;
        b.putInt(start, h).putInt(start + 417, h | 512).putInt(start + 835, h);
        int[] reads = {0};
        Mp3FrameIndex.ReadAt input = (dst, offset) -> {
            System.arraycopy(data, (int)offset, dst, 0, dst.length);
            reads[0] += dst.length;
            return dst.length;
        };
        long size = first + bytes + 128L;
        var range = Mp3FrameIndex.linearAudio(size, input);
        require(range != null && range.offset() == start && range.length() == bytes - skip);
        require(reads[0] == 4106);
        require(Mp3FrameIndex.linearAudio(-1, input) == null);
        require(Mp3FrameIndex.linearAudio(size - 129, input) == null);
        require(Mp3FrameIndex.linearAudio(size, (dst, offset) -> 0) == null);
        for (int[] change : new int[][]{
                {info, 0x58696e67}, // Xing (VBR)
                {info + 4, 3},     // no TOC
                {info + 8, frames + 1},
                {info + 12, bytes - 10},
                {start + 417, 0xfff38200}, // mismatched bitrate
                {first, 0xfff3cc00},      // invalid sample rate
                {6, 0x80000000}}) {        // invalid ID3 length
            int old = b.getInt(change[0]);
            b.putInt(change[0], change[1]);
            require(Mp3FrameIndex.linearAudio(size, input) == null);
            b.putInt(change[0], old);
        }
        // MPEG-1, mono with no ID3. The Info offset differs by channel mode.
        b.putInt(0, 0xfffb90c0);
        b.position(21);
        b.putInt(0x496e666f).putInt(7).putInt(frames).putInt(bytes);
        b.putInt(417,0xfffb90c0).putInt(834,0xfffb92c0).putInt(1252,0xfffb90c0);
        range = Mp3FrameIndex.linearAudio(bytes, input);
        require(range != null && range.offset() == 417 && range.length() == bytes - 417);
    }
    public static void main(String[] args) throws Exception {
        linearPlayback();
        Path tmp = Files.createTempFile("frame-index", ".mp3");
        try (RandomAccessFile file = new RandomAccessFile(tmp.toFile(), "rw")) {
            file.write(new byte[]{73,68,51,3,0,0,0,0,0,2,0,0});
            long[] starts = new long[6000];
            byte[] first = null;
            for (int i = -1; i < starts.length; i++) {
                boolean padded = (i&1)!=0, high = i%3==0;
                int bytes = 72000 * (high ? 128 : 64) / 22050 + (padded ? 1 : 0);
                if (i>=0) starts[i] = file.getFilePointer();
                byte[] packet = new byte[bytes];
                packet[0] = -1;
                packet[1] = (byte)0xf3;
                packet[2] = (byte)((high ? 0xc0 : 0x80) + (padded ? 2 : 0));
                packet[6] = (byte)i;
                if (i==0) first=Arrays.copyOf(packet,24);
                file.write(packet);
            }
            int[] reads = {0};
            var input = file.getChannel();
            for(int n:new int[]{4096,4175,5000,1536,5141}) {
                reads[0]=0;
                var result=Mp3FrameIndex.find(input,"first",22050,n,first,()->reads[0]++);
                require(result!=null && result.offset()==starts[n] && result.samples()==576L*n);
                require(result.prefix()[6]==(byte)n);
                if (n==4175) require(reads[0]==1);
            }
            require(Mp3FrameIndex.find(input,"first",44100,5000,first,()->{})==null);
            require(Mp3FrameIndex.find(input,"first",22050,5000,new byte[24],()->{})==null);
            file.seek(starts[2048]);
            file.write(0);
            require(Mp3FrameIndex.find(input,"changed",22050,5000,first,()->{})==null);
            System.out.println("MP3 index checks passed");
        } finally {
            Files.deleteIfExists(tmp);
        }
    }
}

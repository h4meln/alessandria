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
    public static void main(String[] args) throws Exception {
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

package it.alessandria.reader;

import java.io.*;
import java.net.*;
import java.nio.file.Files;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.atomic.AtomicBoolean;

/** Run with javac alongside UpdateDownload.java. No Android device or network required. */
public class UpdateDownloadTest {
    static final byte[] apk=new byte[180000];
    static final UpdateDownload.Progress quiet=(stage,current,total)->{};
    private static HttpURLConnection reply(int status, int first, int length) throws IOException {
        return new HttpURLConnection(URI.create("https://example.invalid/fixture").toURL()){
            public void connect(){}
            public void disconnect(){}
            public boolean usingProxy(){return false;}
            public int getResponseCode(){return status;}
            public long getContentLengthLong(){return apk.length-first;}
            public String getHeaderField(String name){
                return "bytes "+first+"-"+(apk.length-1)+"/"+apk.length;
            }
            public InputStream getInputStream(){
                return new ByteArrayInputStream(apk,first,length);
            }
        };
    }

    private static void check(boolean value){
        if(!value)throw new AssertionError();
    }
    public static void main(String[] args) throws Exception {
        new Random(8).nextBytes(apk);
        String digest="sha256:"+HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(apk));
        File file=Files.createTempFile("update-test-",".apk").toFile();
        try{
            AtomicBoolean active=new AtomicBoolean(true);
            try {
                UpdateDownload.fetch(file,apk.length,digest,offset->reply(200,0,apk.length),
                    active::get,(stage,n,total)->{if(n>0)active.set(false);});
                throw new AssertionError();
            } catch(UpdateDownload.Paused expected){}
            long saved=file.length();
            check(saved>0 && saved<apk.length);
            UpdateDownload.fetch(file,apk.length,digest,offset->{
                check(offset==saved);
                return reply(206,(int)offset,apk.length-(int)offset);
            },()->true,quiet);
            check(Arrays.equals(apk,Files.readAllBytes(file.toPath())));
            UpdateDownload.fetch(file,apk.length,digest,offset->{throw new AssertionError();},()->true,quiet);
            Files.write(file.toPath(),new byte[3400]);
            UpdateDownload.fetch(file,apk.length,digest,offset->reply(200,0,apk.length),()->true,quiet);
            check(Arrays.equals(apk,Files.readAllBytes(file.toPath())));
            Files.write(file.toPath(),new byte[0]);
            List<Long> requests=new ArrayList<>();
            UpdateDownload.fetch(file,apk.length,digest,offset->{
                requests.add(offset);
                return offset==0?reply(200,0,2048):reply(206,2048,apk.length-2048);
            },()->true,quiet);
            check(requests.equals(List.of(0L,2048L)));
            Files.write(file.toPath(),new byte[apk.length]);
            try {
                UpdateDownload.fetch(file,apk.length,digest,offset->{throw new AssertionError();},()->true,quiet);
                throw new AssertionError();
            } catch(UpdateDownload.Invalid expected){check(!file.exists());}
            Files.write(file.toPath(),new byte[4]);
            try {
                UpdateDownload.fetch(file,apk.length,digest,offset->reply(206,1,apk.length-1),()->true,quiet);
                throw new AssertionError();
            } catch(UpdateDownload.Invalid expected){check(!file.exists());}
            System.out.println("Verified pause, resume, cached APK, ignored Range, retry, checksum failure and wrong offset.");
        } finally {Files.deleteIfExists(file.toPath());}
    }
}

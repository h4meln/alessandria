package it.alessandria.reader;

import java.io.*;
import java.net.HttpURLConnection;
import java.security.*;
import java.util.Locale;
import java.util.function.BooleanSupplier;

/** One restartable, digest-bound download in private cache. */
final class UpdateDownload {
    interface Source { HttpURLConnection open(long offset) throws IOException; }
    interface Progress { void report(String stage, long bytes, long total); }
    static final class Paused extends IOException {}
    static final class Invalid extends IOException {
        Invalid(String message) { super(message); }
    }

    private static void active(BooleanSupplier running) throws Paused {
        if (!running.getAsBoolean()) throw new Paused();
    }

    static void fetch(File file, long size, String digest, Source source, BooleanSupplier running,
                      Progress progress) throws IOException, NoSuchAlgorithmException {
        if (size <= 0 || !digest.matches("sha256:[0-9a-f]{64}"))
            throw new Invalid("Invalid release metadata");
        byte[] buffer = new byte[65536];
        try {
            for (int attempt=0; file.length()<size && attempt<3; attempt++) {
                active(running);
                long offset=file.length();
                progress.report(attempt==0 ? "download" : "retry", offset,size);
                try {
                    HttpURLConnection c=source.open(offset);
                    try {
                        int status=c.getResponseCode();
                        if (status==206) {
                            String expected="bytes "+offset+"-"+(size-1)+"/"+size;
                            if (!expected.equals(c.getHeaderField("Content-Range")))
                                throw new Invalid("Invalid update range. Retry the download.");
                        } else if (status==200) {
                            // Servers may ignore Range. Never append a full APK to an old prefix.
                            offset=0;
                        } else {
                            throw new IOException("GitHub HTTP "+status);
                        }
                        long length=c.getContentLengthLong();
                        if (length>=0 && length!=size-offset)
                            throw new Invalid("Incorrect update size. Retry the download.");
                        active(running);
                        try (InputStream input=c.getInputStream();
                             FileOutputStream out=new FileOutputStream(file,offset>0)) {
                            long last=0;
                            for (int n;(n=input.read(buffer))!=-1;) {
                                active(running);
                                if ((offset+=n)>size) throw new Invalid("Update exceeds expected size");
                                out.write(buffer,0,n);
                                long now=System.nanoTime();
                                if (now-last>=350_000_000L || offset==size) {
                                    progress.report("download",offset,size);
                                    last=now;
                                }
                            }
                            if (offset!=size) throw new EOFException("Incomplete update");
                            out.getFD().sync();
                        }
                    } finally { c.disconnect(); }
                } catch (Paused | Invalid e) { throw e; }
                catch (IOException e) {
                    active(running);
                    if (attempt==2 || file.length()>=size) throw e;
                }
            }
            active(running);
            if (file.length()!=size) throw new Invalid("Incorrect update size. Retry the download.");
            progress.report("verify",size,size);
            MessageDigest sha=MessageDigest.getInstance("SHA-256");
            try (InputStream input=new FileInputStream(file)) {
                for (int n;(n=input.read(buffer))!=-1;) {
                    active(running);
                    sha.update(buffer,0,n);
                }
            }
            StringBuilder hex=new StringBuilder("sha256:");
            for (byte b:sha.digest()) hex.append(String.format(Locale.ROOT,"%02x",b&255));
            if (!digest.contentEquals(hex)) throw new Invalid("Checksum mismatch. Retry the download.");
        } catch (Invalid e) {
            file.delete();
            throw e;
        }
    }
}

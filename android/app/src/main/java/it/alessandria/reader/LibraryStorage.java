package it.alessandria.reader;

import android.content.Context;
import android.system.Os;
import android.system.OsConstants;
import java.io.File;
import java.util.LinkedHashMap;
import java.util.Map;

/** Private file sizes only. Neither external folders nor file contents are read. */
final class LibraryStorage {
    static Map<String,Long> checkpoints(Context context) {
        Map<String,Long> result=new LinkedHashMap<>();
        File[] files=context.getFilesDir().listFiles();
        if(files!=null)for(File file:files){
            String name=file.getName();
            if(name.matches("whisper-checkpoint-[a-f0-9-]{36}\\.jsonl"))
                result.put(name.substring("whisper-checkpoint-".length(),name.length()-6),file.length());
        }
        return result;
    }

    private static File[] cachedSources(Context context) {
        File[] files=context.getCacheDir().listFiles((dir,name)->
                name.startsWith("reader-source-") && name.endsWith(".cache"));
        return files==null?new File[0]:files;
    }

    static int cachedSourceCount(Context context) {
        return cachedSources(context).length;
    }

    static long cleanCache(Context context) {
        long bytes=0;
        for(File file:cachedSources(context)){
            long length=file.length();
            if(file.delete())bytes+=length;
        }
        return bytes;
    }
    private final Map<String,Long> totals = new LinkedHashMap<>();
    private boolean incomplete;

    static Map<String,Long> measure(Context app) {
        LibraryStorage report = new LibraryStorage();
        File files = app.getFilesDir();
        for (File item : report.children(app.getDataDir())) {
            if (item.equals(files)) {
                report.books(files);
            } else {
                String category = switch (item.getName()) {
                    case "app_webview" -> "legacy";
                    case "cache", "code_cache" -> "cache";
                    default -> "other";
                };
                report.count(item, category);
            }
        }
        if (report.incomplete) report.totals.put("incomplete",1L);
        return report.totals;
    }

    private File[] children(File dir) {
        File[] list = dir.listFiles();
        if (list != null) return list;
        incomplete = true;
        return new File[0];
    }

    private void books(File files) {
        for (File item : children(files)) {
            String name = item.getName();
            if (name.equals("reader-v1")) {
                for (File book : children(item)) {
                    String file = book.getName();
                    String category;
                    if (file.endsWith(".record") || file.endsWith(".record.writing")) category = "records";
                    else if (file.endsWith(".cover") || file.endsWith(".json")) category = "catalog";
                    else if (file.matches(".*\\.[0-9]+")) category = "imports";
                    else category = "other";
                    count(book,category);
                }
            } else if (name.equals("upgrading")) count(item,"transfer");
            else if (name.startsWith("whisper-checkpoint-") || name.startsWith("whisper-result-"))
                count(item,"speech");
            else if (name.endsWith(".onnx") || name.startsWith("ggml-")) count(item,"models");
            else count(item,"other");
        }
    }

    private void count(File item, String category) {
        try {
            var stat = Os.lstat(item.getPath());
            if (OsConstants.S_ISREG(stat.st_mode)) totals.merge(category,stat.st_size,Long::sum);
            else if (OsConstants.S_ISDIR(stat.st_mode)) {
                for (File child : children(item)) count(child,category);
            }
        } catch (android.system.ErrnoException ignored) {
            incomplete = true; // Cache contents may change while measuring.
        }
    }
}

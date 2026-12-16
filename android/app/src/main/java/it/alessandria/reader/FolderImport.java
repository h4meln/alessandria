package it.alessandria.reader;

import android.app.Activity;
import android.content.ContentResolver;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.provider.DocumentsContract;
import android.provider.DocumentsContract.Document;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceResponse;
import org.json.JSONArray;
import org.json.JSONObject;
import java.io.ByteArrayInputStream;
import java.io.FileNotFoundException;
import java.io.FilterInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayDeque;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

final class FolderImport {
    static final int PICK_FOLDER = 2;
    private static final String PREFIX = "/folder-import/";
    private volatile Activity activity;
    private final android.content.Context context;
    private final ContentResolver resolver;
    private final android.webkit.WebView view;
    private volatile Uri selected;
    private String pickerResult;
    private volatile Map<String, Uri> files = Collections.emptyMap();

    FolderImport(Activity activity, android.webkit.WebView view) {
        this.view = view;
        this.activity = activity;
        this.context = activity.getApplicationContext();
        resolver = activity.getContentResolver();
    }

    void attach(Activity owner) { activity = owner; }

    @JavascriptInterface public void pick() {
        Activity owner = activity;
        if (owner == null) return;
        owner.runOnUiThread(() -> {
            if (owner != activity || owner.isFinishing()) return;
            try {
                owner.startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), PICK_FOLDER);
            } catch (android.content.ActivityNotFoundException unavailable) {
                completePicker(null, null, "No folder picker is available on this device.");
            }
        });
    }

    void accept(Intent intent) {
        Uri tree = intent == null ? null : intent.getData();
        if (tree == null || !"content".equals(tree.getScheme()) || !DocumentsContract.isTreeUri(tree)) {
            completePicker(null, null, null);
            return;
        }
        selected = tree;
        try {
            resolver.takePersistableUriPermission(tree, intent.getFlags() & Intent.FLAG_GRANT_READ_URI_PERMISSION);
        } catch (SecurityException ignored) {
            // Some providers grant access only for the current activity.
        }
        String id = DocumentsContract.getTreeDocumentId(tree);
        String path = id.startsWith("primary:") ? "Internal storage/" + id.substring(8) : id;
        completePicker(tree.toString(), path, null);
    }

    private synchronized void completePicker(String tree, String path, String error) {
        pickerResult = new JSONArray().put(tree).put(path).put(error).toString();
        view.evaluateJavascript("window.readFolderSelection?.()", null);
    }

    @JavascriptInterface public synchronized String takePickerResult() {
        String result = pickerResult;
        pickerResult = null;
        return result;
    }

    @JavascriptInterface public boolean transcribeWindow(String treeValue, String documentId, String id,
            String language, String backend, double center, int seconds) {
        Uri tree = Uri.parse(treeValue);
        if (documentId == null || !granted(tree)) return false;
        return WhisperBridge.instance(context).startDocumentWindow(id,
            DocumentsContract.buildDocumentUriUsingTree(tree, documentId), language, backend, center, seconds);
    }

    @JavascriptInterface public boolean transcribeDocument(String treeValue, String documentId, String id,
            String language, String backend) {
        Uri tree = Uri.parse(treeValue);
        if (documentId == null || !granted(tree)) return false;
        return WhisperBridge.instance(context).startDocument(id,
            DocumentsContract.buildDocumentUriUsingTree(tree, documentId), language, backend);
    }

    private final java.util.concurrent.ConcurrentHashMap<String, String> ctcResults =
        new java.util.concurrent.ConcurrentHashMap<>();
    private final java.util.concurrent.atomic.AtomicBoolean ctcBusy = new java.util.concurrent.atomic.AtomicBoolean();

    private java.io.File acousticModel() {
        return new java.io.File(context.getFilesDir(), "italian-ctc-94009e74.onnx");
    }

    @JavascriptInterface public boolean hasItalianAcoustics() {
        if (acousticModel().length() != 356296099L) return false;
        try { Class.forName("it.alessandria.reader.AcousticAlignment", false, context.getClassLoader()); return true; }
        catch (ClassNotFoundException unavailable) { return false; }
    }

    @JavascriptInterface public boolean alignItalianClip(String treeValue, String documentId, String id,
            double center, String reference, String encodedPcm, double origin) {
        if (WhisperBridge.instance(context).batteryPaused()) return false;
        Uri tree = Uri.parse(treeValue);
        if (!hasItalianAcoustics() || !granted(tree) || documentId == null || !Double.isFinite(center)
                || center < 0 || !Double.isFinite(origin) || origin < 0 || reference == null
                || reference.length() > 500 || reference.isBlank() || encodedPcm == null || encodedPcm.length() > 1100000
                || !id.matches("[0-9a-f-]{36}") || !ctcBusy.compareAndSet(false, true)) return false;
        ctcResults.put(id, "");
        new Thread(() -> {
            try {
                android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND);
                byte[] pcm;
                double start = origin;
                if (encodedPcm.isEmpty()) {
                    var clip = WhisperEngine.extractCtcClip(context, DocumentsContract.buildDocumentUriUsingTree(tree, documentId), center);
                    pcm = clip.pcm();
                    start = clip.origin();
                } else pcm = android.util.Base64.decode(encodedPcm, android.util.Base64.DEFAULT);
                if (pcm.length < 800 || pcm.length > 800000 || pcm.length % 2 != 0) throw new IOException("Unexpected PCM size");
                var align = Class.forName("it.alessandria.reader.AcousticAlignment")
                    .getMethod("align", java.io.File.class, java.io.File.class, byte[].class, double.class, String.class);
                String result = (String)align.invoke(null, acousticModel(), context.getCacheDir(), pcm, start, reference);
                ctcResults.replace(id, result);
            } catch (Exception | LinkageError failure) {
                ctcResults.replace(id, "{}");
            } finally { ctcBusy.set(false); }
        }, "local-italian-acoustics").start();
        return true;
    }

    @JavascriptInterface public boolean alignCtc(String treeValue, String documentId, String id,
            double center, String excerpt) {
        if (WhisperBridge.instance(context).batteryPaused()) return false;
        Uri tree = Uri.parse(treeValue);
        if (!granted(tree) || documentId == null || !Double.isFinite(center) || center < 0
                || excerpt == null || excerpt.length() > 2000 || excerpt.isBlank()
                || !id.matches("[0-9a-f-]{36}") || !ctcBusy.compareAndSet(false, true)) return false;
        ctcResults.put(id, "");
        new Thread(() -> {
            java.net.HttpURLConnection connection = null;
            try {
                android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND);
                // Avoid decoding the source when no optional companion is listening.
                try (java.net.Socket probe = new java.net.Socket()) {
                    probe.connect(new java.net.InetSocketAddress("127.0.0.1", 8765), 300);
                }
                var clip = WhisperEngine.extractCtcClip(context,
                    DocumentsContract.buildDocumentUriUsingTree(tree, documentId), center);
                byte[] request = new JSONObject().put("reference", excerpt).put("origin", clip.origin())
                    .put("pcm", android.util.Base64.encodeToString(clip.pcm(), android.util.Base64.NO_WRAP))
                    .toString().getBytes(StandardCharsets.UTF_8);
                connection = (java.net.HttpURLConnection) new java.net.URL("http://127.0.0.1:8765/ctc").openConnection();
                connection.setConnectTimeout(1500);
                connection.setReadTimeout(18000);
                connection.setInstanceFollowRedirects(false);
                connection.setRequestMethod("POST");
                connection.setDoOutput(true);
                connection.setRequestProperty("Content-Type", "application/json");
                connection.setFixedLengthStreamingMode(request.length);
                try (var output = connection.getOutputStream()) { output.write(request); }
                if (connection.getResponseCode() != 200) throw new IOException("CTC rejected the clip.");
                try (var input = connection.getInputStream()) {
                    var data = new java.io.ByteArrayOutputStream();
                    byte[] buffer = new byte[4096];
                    for (int count; (count = input.read(buffer)) != -1;) {
                        if (data.size() + count > 65536) throw new IOException("CTC result too large.");
                        data.write(buffer, 0, count);
                    }
                    ctcResults.replace(id, data.toString(StandardCharsets.UTF_8.name()));
                }
            } catch (Exception ignored) {
                ctcResults.replace(id, "{}");
            } finally {
                if (connection != null) connection.disconnect();
                ctcBusy.set(false);
            }
        }, "ebook-ctc").start();
        return true;
    }

    @JavascriptInterface public String takeCtc(String id) {
        String result = ctcResults.get(id);
        if (result != null && !result.isEmpty()) ctcResults.remove(id);
        return result;
    }

    @JavascriptInterface public void discardCtc(String id) { ctcResults.remove(id); }

    // Only selected trees and still-granted tree URIs can be scanned.
    private boolean granted(Uri tree) {
        return "content".equals(tree.getScheme()) && DocumentsContract.isTreeUri(tree)
            && (tree.equals(selected) || resolver.getPersistedUriPermissions().stream()
                .anyMatch(permission -> permission.isReadPermission() && tree.equals(permission.getUri())));
    }

    WebResourceResponse serve(Uri request, Map<String, String> headers) {
        String path = request.getPath();
        if (path == null || !path.startsWith(PREFIX)) return null;
        try {
            if (path.equals(PREFIX + "lookup")) {
                Uri tree = Uri.parse(request.getQueryParameter("tree"));
                if (!granted(tree)) return json(403, "Forbidden", "{}");
                String id = DocumentsContract.getTreeDocumentId(tree);
                String[] columns = {Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_SIZE};
                long size = -1;
                for (String name : request.getQueryParameter("path").split("/")) {
                    Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, id);
                    id = null;
                    try (Cursor cursor = resolver.query(children, columns, null, null, null)) {
                        while (cursor != null && cursor.moveToNext()) {
                            if (!name.equals(cursor.getString(1))) continue;
                            if (id != null) return json(409, "Ambiguous", "{}");
                            id = cursor.getString(0);
                            size = cursor.isNull(2) ? -1 : cursor.getLong(2);
                        }
                    }
                    if (id == null) throw new FileNotFoundException();
                }
                return json(200, "OK", new JSONObject().put("documentId", id).put("size", size).toString());
            }
            if (path.equals(PREFIX + "index")) {
                files = Collections.emptyMap();
                String value = request.getQueryParameter("tree");
                Uri tree = value == null ? Uri.EMPTY : Uri.parse(value);
                if (!granted(tree)) return json(403, "Forbidden", "{\"error\":\"Choose this folder again to grant access.\"}");
                Map<String, Uri> documents = new HashMap<>();
                JSONArray entries = new JSONArray();
                scan(tree, documents, entries);
                files = Collections.unmodifiableMap(documents);
                return json(200, "OK", entries.toString());
            }
            if (path.equals(PREFIX + "finish")) {
                files = Collections.emptyMap();
                return json(200, "OK", "{}");
            }
            Uri file = path.startsWith(PREFIX + "file/") ? files.get(path.substring((PREFIX + "file/").length())) : null;
            if (path.equals(PREFIX + "document")) {
                Uri tree = Uri.parse(request.getQueryParameter("tree"));
                String document = request.getQueryParameter("document");
                if (!granted(tree) || document == null) return json(403, "Forbidden", "{}");
                // DocumentsProvider enforces that the document belongs to the granted tree.
                file = DocumentsContract.buildDocumentUriUsingTree(tree, document);
            }
            if (file != null) {
                if ("1".equals(request.getQueryParameter("media"))) return media(file, headers);
                String startValue = request.getQueryParameter("start");
                if (startValue == null) {
                    var stream = resolver.openInputStream(file);
                    if (stream != null) return new WebResourceResponse("application/octet-stream", null, 200, "OK",
                        Collections.singletonMap("Cache-Control", "no-store"), stream);
                } else {
                    long start = Long.parseLong(startValue);
                    long end = Long.parseLong(request.getQueryParameter("end"));
                    if (start < 0 || end <= start || end - start > 32 * 1024 * 1024) {
                        return json(400, "Bad Request", "{}");
                    }
                    return range(file, start, end - start, "application/octet-stream", 200,
                        Map.of("Cache-Control", "no-store", "Content-Length", Long.toString(end - start)));
                }
            }
        } catch (FileNotFoundException unavailable) {
            return json(404, "Not Found", "{\"error\":\"A folder item is no longer available.\"}");
        } catch (Exception error) {
            return json(400, "Bad Request", "{\"error\":\"Could not read the selected folder.\"}");
        }
        return json(404, "Not Found", "{}");
    }

    private WebResourceResponse media(Uri document, Map<String, String> headers) throws IOException {
        long length;
        try (Cursor cursor = resolver.query(document, new String[]{Document.COLUMN_SIZE}, null, null, null)) {
            length = cursor != null && cursor.moveToFirst() && !cursor.isNull(0) ? cursor.getLong(0) : -1;
        }
        String mime = resolver.getType(document);
        if (mime == null) mime = "application/octet-stream";
        String requested = headers.entrySet().stream().filter(entry -> entry.getKey().equalsIgnoreCase("range"))
            .map(Map.Entry::getValue).findFirst().orElse("");
        if (length <= 0) {
            InputStream stream = resolver.openInputStream(document);
            if (stream == null) throw new FileNotFoundException();
            return new WebResourceResponse(mime, null, stream);
        }
        if (requested.isEmpty()) return range(document, 0, length, mime, 200,
            Map.of("Accept-Ranges", "bytes", "Content-Length", Long.toString(length)));
        var match = java.util.regex.Pattern.compile("bytes=(\\d*)-(\\d*)").matcher(requested);
        if (!match.matches() || (match.group(1).isEmpty() && match.group(2).isEmpty())) {
            return json(416, "Range Not Satisfiable", "{}");
        }
        long start = match.group(1).isEmpty() ? Math.max(0, length - Long.parseLong(match.group(2))) : Long.parseLong(match.group(1));
        long end = match.group(1).isEmpty() || match.group(2).isEmpty() ? length - 1
            : Math.min(length - 1, Long.parseLong(match.group(2)));
        if (start > end) return json(416, "Range Not Satisfiable", "{}");
        // WebView seeks its intercepted InputStream to the requested byte itself.
        // Start at file offset zero or the media decoder skips the offset twice.
        return range(document, 0, end + 1, mime, 206, Map.of(
            "Accept-Ranges", "bytes", "Content-Length", Long.toString(end - start + 1),
            "Content-Range", "bytes " + start + "-" + end + "/" + length));
    }

    private WebResourceResponse range(Uri document, long start, long length, String mime, int status,
            Map<String, String> headers) throws IOException {
        InputStream stream = resolver.openInputStream(document);
        if (stream == null) throw new FileNotFoundException();
        try {
            while (start > 0) {
                long skipped = stream.skip(start);
                if (skipped != 0) start -= skipped;
                else if (stream.read() == -1) throw new IOException("Archive range exceeds file size.");
                else start--;
            }
        } catch (IOException error) {
            stream.close();
            throw error;
        }
        InputStream slice = new FilterInputStream(stream) {
            private long remaining = length;

            @Override public int read() throws IOException {
                if (remaining == 0) return -1;
                int value = in.read();
                if (value != -1) remaining--;
                return value;
            }

            @Override public int read(byte[] buffer, int offset, int count) throws IOException {
                if (count == 0) return 0;
                if (remaining == 0) return -1;
                int read = in.read(buffer, offset, (int) Math.min(count, remaining));
                if (read > 0) remaining -= read;
                return read;
            }

            @Override public long skip(long count) throws IOException {
                if (count <= 0) return 0;
                long skipped = in.skip(Math.min(count, remaining));
                remaining -= skipped;
                return skipped;
            }

            @Override public int available() throws IOException {
                return (int) Math.min(remaining, in.available());
            }
        };
        return new WebResourceResponse(mime, null, status, status == 206 ? "Partial Content" : "OK", headers, slice);
    }

    private record Directory(String id, String relative) {}

    private void scan(Uri tree, Map<String, Uri> documents, JSONArray entries) throws Exception {
        var pending = new ArrayDeque<Directory>();
        Set<String> visited = new HashSet<>();
        pending.add(new Directory(DocumentsContract.getTreeDocumentId(tree), ""));
        while (!pending.isEmpty()) {
            Directory directory = pending.removeFirst();
            if (visited.add(directory.id())) scanChildren(tree, directory, pending, documents, entries);
        }
    }

    private void scanChildren(Uri tree, Directory directory, ArrayDeque<Directory> pending,
            Map<String, Uri> documents, JSONArray entries) throws Exception {
        Uri children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, directory.id());
        String[] columns = { Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE, Document.COLUMN_SIZE };
        try (Cursor cursor = resolver.query(children, columns, null, null, null)) {
            if (cursor == null) throw new FileNotFoundException();
            while (cursor.moveToNext()) {
                String id = cursor.getString(0), name = cursor.getString(1), mime = cursor.getString(2);
                if (name == null || name.isEmpty()) continue;
                String path = directory.relative() + name;
                if (Document.MIME_TYPE_DIR.equals(mime)) {
                    pending.addLast(new Directory(id, path + "/"));
                } else {
                    String key = UUID.randomUUID().toString();
                    documents.put(key, DocumentsContract.buildDocumentUriUsingTree(tree, id));
                    entries.put(new JSONObject().put("name", name).put("path", path).put("type", mime).put("documentId", id)
                        .put("size", cursor.isNull(3) ? -1 : cursor.getLong(3)).put("url", PREFIX + "file/" + key));
                }
            }
        }
    }

    private static WebResourceResponse json(int code, String reason, String value) {
        return new WebResourceResponse("application/json", "UTF-8", code, reason,
            Collections.singletonMap("Cache-Control", "no-store"), new ByteArrayInputStream(value.getBytes(StandardCharsets.UTF_8)));
    }
}

package it.alessandria.reader;

import android.content.Context;
import android.content.Intent;
import android.content.MutableContextWrapper;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.util.Collections;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

final class ReaderSession {
    private static final String HOST = "alessandria.local";
    private static ReaderSession detached;
    private final Context context;
    private final MutableContextWrapper wrapper;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Set<String> work = new HashSet<>();
    final WebView reader;
    final FolderImport folders;
    private MainActivity owner;
    private volatile boolean visible;
    private boolean playbackRetained;
    private boolean dark;
    private boolean immersive;
    private String playbackState = "stopped";
    String playbackTitle = "";
    long playbackPosition, playbackDuration;

    static ReaderSession open(MainActivity owner) {
        ReaderSession session = detached;
        detached = null;
        if (session == null) session = new ReaderSession(owner);
        session.owner = owner;
        session.wrapper.setBaseContext(owner);
        session.folders.attach(owner);
        owner.applyChrome(session.dark, session.immersive);
        return session;
    }

    private ReaderSession(MainActivity owner) {
        context = owner.getApplicationContext();
        wrapper = new MutableContextWrapper(owner);
        reader = new WebView(wrapper);
        reader.setBackgroundColor(0xff171c19);
        folders = new FolderImport(owner, reader);
        reader.getSettings().setJavaScriptEnabled(true);
        reader.getSettings().setDomStorageEnabled(true);
        reader.getSettings().setAllowFileAccess(false);
        reader.getSettings().setMediaPlaybackRequiresUserGesture(false);
        reader.addJavascriptInterface(this, "AndroidPlayback");
        reader.addJavascriptInterface(WhisperBridge.instance(context), "AndroidWhisper");
        reader.addJavascriptInterface(folders, "AndroidFolders");
        reader.addJavascriptInterface(this, "AndroidLibraryWork");
        reader.addJavascriptInterface(new Object() {
            @JavascriptInterface public void event(String name, String json) {
                if (json == null || name == null) return;
                main.post(() -> {
                    MainActivity current = ReaderSession.this.owner;
                    if (current != null) current.publish(name, json);
                });
            }
        }, "AndroidMaterial");
        reader.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return true;
            }

            @Override public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                Uri url = request.getUrl();
                if (!HOST.equals(url.getHost()) || !"https".equals(url.getScheme())) return null;
                if ("GET".equals(request.getMethod())) {
                    WebResourceResponse folder = folders.serve(url, request.getRequestHeaders());
                    if (folder != null) return folder;
                }
                String path = url.getPath();
                if (path == null || path.equals("/")) path = "/index.html";
                String mime = path.endsWith(".js") || path.endsWith(".mjs") ? "text/javascript"
                    : path.endsWith(".css") ? "text/css"
                    : path.endsWith(".wasm") ? "application/wasm"
                    : path.endsWith(".bcmap") || path.endsWith(".pfb") || path.endsWith(".ttf")
                        ? "application/octet-stream" : "text/html";
                try {
                    Map<String, String> headers = path.endsWith(".html") ? Collections.singletonMap(
                        "Content-Security-Policy",
                        "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; "
                            + "img-src 'self' blob: data:; media-src 'self' blob:; worker-src 'self' blob:; "
                            + "connect-src 'self' https:; frame-src 'none'; object-src 'none'; base-uri 'none'")
                        : Collections.emptyMap();
                    return new WebResourceResponse(mime, "UTF-8", 200, "OK", headers, context.getAssets().open(path.substring(1)));
                } catch (IOException missing) {
                    return new WebResourceResponse("text/plain", "UTF-8", 404, "Not Found",
                        Collections.emptyMap(), new ByteArrayInputStream(new byte[0]));
                }
            }
        });
    }

    void loadIfNeeded() {
        if (reader.getUrl() == null) reader.loadUrl("https://" + HOST + "/");
        else reader.evaluateJavascript("window.materialCommand?.({op:'sync'})", null);
    }

    @JavascriptInterface public String appVersion() { return BuildConfig.VERSION_NAME; }

    @JavascriptInterface public boolean openUpdate(String version) {
        // The WebView can request only an Alessandria release, never an arbitrary URL or intent.
        if (!visible || version == null || !version.matches("[0-9]{1,8}\\.[0-9]{1,8}\\.[0-9]{1,8}")) return false;
        Uri apk = Uri.parse("https://github.com/h4meln/alessandria/releases/download/v" + version
            + "/Alessandria-" + version + ".apk");
        try {
            context.startActivity(new Intent(Intent.ACTION_VIEW, apk)
                .addCategory(Intent.CATEGORY_BROWSABLE).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
            return true;
        } catch (android.content.ActivityNotFoundException | SecurityException unavailable) {
            return false;
        }
    }

    @JavascriptInterface public synchronized void keepRunning(String key, boolean active) {
        if (!"folder".equals(key) && !"server".equals(key)) return;
        if (active) {
            if (work.isEmpty()) {
                LibraryWorkService.active = true;
                LibraryWorkService.owner = this;
                try {
                    context.startForegroundService(new Intent(context, LibraryWorkService.class));
                } catch (RuntimeException blocked) {
                    LibraryWorkService.active = false;
                    LibraryWorkService.owner = null;
                    return;
                }
            }
            work.add(key);
        } else if (work.remove(key) && work.isEmpty()) {
            LibraryWorkService.active = false;
            main.post(() -> {
                LibraryWorkService.stopWhenIdle();
                if (owner == null && detached == this && !isWorking()) {
                    detached = null;
                    reader.destroy();
                }
            });
        }
    }

    @JavascriptInterface public void setChromeTheme(boolean dark) {
        main.post(() -> {
            this.dark = dark;
            if (owner != null) owner.applyChrome(this.dark, immersive);
        });
    }

    @JavascriptInterface public void setImmersive(boolean immersive) {
        main.post(() -> {
            this.immersive = immersive;
            if (owner != null) owner.applyChrome(dark, this.immersive);
        });
    }

    void stopLibraryWork() { reader.evaluateJavascript("window.stopBackgroundOperations?.()", null); }

    void setVisible(boolean visible) { this.visible = visible; }

    @JavascriptInterface public boolean isVisible() { return visible; }

    @JavascriptInterface public void updatePlayback(String state, String title, long position, long duration) {
        main.post(() -> {
            playbackState = state;
            playbackTitle = title;
            playbackPosition = position;
            playbackDuration = duration;
            if ("stopped".equals(state)) {
                if (PlaybackService.owner == this) context.stopService(new Intent(context, PlaybackService.class));
                return;
            }
            if (!playbackRetained) {
                if (!playing()) return;
                PlaybackService.owner = this;
                playbackRetained = true;
                try { context.startForegroundService(new Intent(context, PlaybackService.class)); }
                catch (RuntimeException blocked) { PlaybackService.owner = null; releasePlayback(); }
            } else if (PlaybackService.current != null) PlaybackService.current.refresh();
        });
    }

    boolean playing() { return "playing".equals(playbackState); }

    void playbackCommand(String command, long position) {
        reader.evaluateJavascript("window.playbackCommand?.('" + command + "'," + position + ")", null);
    }

    void releasePlayback() {
        playbackRetained = false;
        if (owner == null && detached == this && !isWorking()) {
            detached = null;
            reader.destroy();
        }
    }

    @JavascriptInterface public boolean notificationsAllowed() {
        return context.getSystemService(android.app.NotificationManager.class).areNotificationsEnabled();
    }

    @JavascriptInterface public void requestNotifications() {
        main.post(() -> {
            if (owner != null && android.os.Build.VERSION.SDK_INT >= 33)
                owner.requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, 30);
        });
    }

    private synchronized boolean isWorking() { return playbackRetained || !work.isEmpty(); }

    void detach(MainActivity activity) {
        if (owner != activity) return;
        owner = null;
        folders.attach(null);
        reader.setWebChromeClient(null);
        wrapper.setBaseContext(context);
        if (isWorking()) detached = this;
        else reader.destroy();
    }
}

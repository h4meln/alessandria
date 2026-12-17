package it.alessandria.reader;

import android.content.Intent;
import android.net.Uri;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.view.View;
import android.view.ViewGroup;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;
import org.json.JSONObject;

public final class MainActivity extends FlutterActivity {
    private static final int PICK_FILES = 1;
    private WebView reader;
    private ValueCallback<Uri[]> picker;
    private ReaderSession session;
    private MethodChannel channel;

    @Override public void configureFlutterEngine(FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        session = ReaderSession.open(this);
        reader = session.reader;
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "alessandria/reader");
        channel.setMethodCallHandler((call, reply) -> {
            if (!"command".equals(call.method) || !(call.arguments instanceof String)) {
                reply.notImplemented();
                return;
            }
            String request = JSONObject.quote((String)call.arguments);
            reader.evaluateJavascript("window.materialCommand?.(JSON.parse(" + request + "))", null);
            reply.success(null);
        });
        engine.getPlatformViewsController().getRegistry().registerViewFactory("alessandria/page",
            new PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                @Override public PlatformView create(android.content.Context context, int id, Object args) {
                    if (reader.getParent() instanceof ViewGroup parent) parent.removeView(reader);
                    session.loadIfNeeded();
                    return new PlatformView() {
                        @Override public View getView() { return reader; }
                        @Override public void dispose() { /* ReaderSession owns the media and document lifecycle. */ }
                    };
                }
            });
        reader.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback,
                    FileChooserParams params) {
                if (picker != null) picker.onReceiveValue(null);
                picker = callback;
                Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*")
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, params.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE);
                try {
                    startActivityForResult(intent, PICK_FILES);
                } catch (android.content.ActivityNotFoundException unavailable) {
                    picker.onReceiveValue(null);
                    picker = null;
                }
                return true;
            }
        });
    }

    void publish(String event, String json) {
        if (channel != null) channel.invokeMethod(event, json);
    }

    void applyChrome(boolean dark, boolean immersive) {
        // Flutter owns the system bars and safe areas.
    }

    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (request == FolderImport.PICK_FOLDER) {
            session.folders.accept(result == RESULT_OK ? data : null);
            return;
        }
        if (request != PICK_FILES || picker == null) return;
        Uri[] selection = WebChromeClient.FileChooserParams.parseResult(result, data);
        if (result == RESULT_OK && data != null && data.getClipData() != null) {
            selection = new Uri[data.getClipData().getItemCount()];
            for (int index = 0; index < selection.length; index++) {
                selection[index] = data.getClipData().getItemAt(index).getUri();
            }
        }
        picker.onReceiveValue(selection);
        picker = null;
    }

    @Override public void cleanUpFlutterEngine(FlutterEngine engine) {
        if (channel != null) channel.setMethodCallHandler(null);
        channel = null;
        super.cleanUpFlutterEngine(engine);
    }

    @Override protected void onStart() {
        super.onStart();
        session.setVisible(true);
    }

    @Override protected void onStop() {
        session.setVisible(false);
        super.onStop();
    }

    @Override protected void onDestroy() {
        if (picker != null) {
            picker.onReceiveValue(null);
            picker = null;
        }
        if (reader != null) {
            if (reader.getParent() instanceof ViewGroup root) root.removeView(reader);
            session.detach(this);
        }
        super.onDestroy();
    }
}



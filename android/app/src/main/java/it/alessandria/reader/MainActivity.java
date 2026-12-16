package it.alessandria.reader;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Insets;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.widget.FrameLayout;

public final class MainActivity extends Activity {
    private static final int PICK_FILES = 1;
    private WebView reader;
    private FrameLayout root;
    private ValueCallback<Uri[]> picker;
    private ReaderSession session;
    private boolean darkChrome;
    private boolean keyboardVisible;


    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().setStatusBarContrastEnforced(false);
        getWindow().getDecorView().setBackgroundColor(0xff171c19);
        getWindow().setStatusBarColor(android.graphics.Color.TRANSPARENT);
        getWindow().setNavigationBarColor(android.graphics.Color.TRANSPARENT);
        getWindow().setNavigationBarContrastEnforced(false);
        root = new FrameLayout(this);
        root.setBackgroundColor(0xff171c19);
        if (Build.VERSION.SDK_INT >= 30) getWindow().setDecorFitsSystemWindows(false);
        root.setOnApplyWindowInsetsListener((view, insets) -> {
            Insets safeArea = Build.VERSION.SDK_INT >= 30
                ? insets.getInsets(WindowInsets.Type.displayCutout()
                    | WindowInsets.Type.ime())
                : insets.getSystemWindowInsets();
            int top = safeArea.top;
            if (Build.VERSION.SDK_INT >= 30) {
                boolean visible = insets.isVisible(WindowInsets.Type.ime());
                if (visible != keyboardVisible) {
                    keyboardVisible = visible;
                    applySystemBars();
                }
            }
            if (Build.VERSION.SDK_INT >= 30 && insets.isVisible(WindowInsets.Type.ime())) {
                top = Math.max(top, insets.getInsetsIgnoringVisibility(WindowInsets.Type.statusBars()).top);
            }
            view.setPadding(safeArea.left, top, safeArea.right, safeArea.bottom);
            return Build.VERSION.SDK_INT >= 30 ? WindowInsets.CONSUMED : insets.consumeSystemWindowInsets();
        });
        session = ReaderSession.open(this);
        reader = session.reader;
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
        root.addView(reader, new FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        setContentView(root);
        session.loadIfNeeded();
    }

    void applyChrome(boolean dark, boolean immersive) {
        darkChrome = dark;
        int color = dark ? 0xff211a26 : 0xfffaf6ef;
        root.setBackgroundColor(color);
        applySystemBars();
    }

    private void applySystemBars() {
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController controller = getWindow().getInsetsController();
            if (controller == null) return;
            int lightBars = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            controller.setSystemBarsAppearance(darkChrome ? 0 : lightBars, lightBars);
            controller.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            if (keyboardVisible) controller.show(WindowInsets.Type.statusBars());
            else controller.hide(WindowInsets.Type.systemBars());
        } else {
            int flags = darkChrome ? 0 : View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR;
            flags |= View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY;
            getWindow().getDecorView().setSystemUiVisibility(flags);
        }
    }

    @Override public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) applySystemBars();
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

    @Override public void onBackPressed() {
        reader.evaluateJavascript("window.readerBack?.() === true", handled -> {
            if (!"true".equals(handled)) finish();
        });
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
            if (reader.getParent() instanceof FrameLayout root) root.removeView(reader);
            session.detach(this);
        }
        super.onDestroy();
    }
}



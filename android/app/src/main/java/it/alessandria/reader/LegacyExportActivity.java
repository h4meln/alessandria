package it.alessandria.reader;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;

// The old IndexedDB origin is accessible only through Android's WebView API.
// Run the one-time transfer outside the Flutter process. No book is rendered,
// no external URL is loaded and the old database remains available for retry.
public final class LegacyExportActivity extends Activity {
    private WebView exporter;
    private File directory;
    private FileOutputStream output;
    private boolean finished;
    @Override public void onBackPressed() { complete("Transfer cancelled. Original library preserved."); }
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        android.widget.TextView message = new android.widget.TextView(this);
        message.setGravity(android.view.Gravity.CENTER);
        message.setTextSize(20);
        message.setPadding(42,40,42,40);
        message.setText("Moving your books to the Flutter reader…\nKeep this screen open during the one-time transfer.");
        setContentView(message);
        directory = new File(getFilesDir(),"upgrading");
        try (var source=getAssets().open("upgrade.js")) {
            if(!directory.isDirectory()&&!directory.mkdir())throw new java.io.IOException("Cannot create library");
            java.io.ByteArrayOutputStream data=new java.io.ByteArrayOutputStream();
            byte[] buf=new byte[4096];int n;
            while((n=source.read(buf))>=0)data.write(buf,0,n);
            String script = new String(data.toByteArray(),StandardCharsets.UTF_8);
            exporter=new WebView(this);
            var options=exporter.getSettings();
            options.setBlockNetworkLoads(true);
            options.setAllowFileAccess(false);
            options.setAllowContentAccess(false);
            options.setDomStorageEnabled(true);
            options.setJavaScriptEnabled(true);
            exporter.addJavascriptInterface(this,"Upgrade");
            exporter.loadDataWithBaseURL("https://alessandria.local/","<!doctype html><meta charset=utf-8><script>"+script+"</script>","text/html","UTF-8",null);
        } catch (Exception e) {complete(e.toString());}
    }
    @JavascriptInterface public synchronized String begin(String name) {
        if(finished || output!=null || !name.matches("library\\.json|[A-Za-z0-9_-]+\\.(?:[0-9]+|cover|record)"))return "Invalid transfer record";
        try {output=new FileOutputStream(new File(directory,name));return "";}
        catch(Exception e){return e.toString();}
    }
    @JavascriptInterface public synchronized String chunk(String encoded) {
        try {output.write(Base64.decode(encoded,Base64.DEFAULT));return "";}
        catch(Exception e){return e.toString();}
    }
    @JavascriptInterface public synchronized String end() {
        try {output.close();output=null;return "";} catch(Exception e){return e.toString();}
    }
    @JavascriptInterface public synchronized void complete(String reason) {
        if(finished)return;
        finished=true;
        runOnUiThread(()->{
            File target=new File(getFilesDir(),"reader-v1");
            boolean success=reason.isEmpty() && new File(directory,"library.json").isFile() && !target.exists() && directory.renameTo(target);
            setResult(success?RESULT_OK:RESULT_CANCELED,new Intent().putExtra("message",reason));
            finish();
        });
    }
    @Override protected void onDestroy(){
        if(exporter!=null)exporter.destroy();
        if(output!=null)try{output.close();}catch(Exception ignored){}
        super.onDestroy();
        // This manifest component is the only one in :legacy_export.
        android.os.Process.killProcess(android.os.Process.myPid());
    }
}

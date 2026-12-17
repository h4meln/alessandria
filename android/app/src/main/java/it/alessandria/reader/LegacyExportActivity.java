package it.alessandria.reader;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.util.Base64;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.ProgressBar;
import android.widget.Button;
import android.view.Gravity;
import android.content.res.ColorStateList;
import android.text.format.Formatter;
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
    private TextView counter, detail;
    private ProgressBar progress;
    private long size, received, lastUpdate;
    private boolean media;

    private int dp(int px){return Math.round(px*getResources().getDisplayMetrics().density);}
    private TextView label(LinearLayout layout, String text, int sp, int color, int top) {
        TextView line=new TextView(this);
        line.setText(text);
        line.setTextSize(sp);
        line.setTextColor(color);
        line.setPadding(0,dp(top),0,0);
        layout.addView(line);
        return line;
    }

    private void showTransfer() {
        getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        int accent=0xff9ad6bc, ink=0xffeff5ed, muted=0xffc1cec8;
        LinearLayout panel=new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setGravity(Gravity.CENTER_VERTICAL);
        panel.setBackgroundColor(0xff10241e);
        panel.setPadding(dp(32),dp(40),dp(32),dp(40));
        label(panel,"ALESSANDRIA",13,accent,0).setLetterSpacing(.15f);
        label(panel,"Preparing your library",32,ink,18).setTypeface(android.graphics.Typeface.SERIF);
        counter=label(panel,"Opening your previous library…",17,ink,28);
        progress=new ProgressBar(this,null,android.R.attr.progressBarStyleHorizontal);
        progress.setMax(1000);
        progress.setIndeterminate(true);
        progress.setProgressTintList(ColorStateList.valueOf(accent));
        progress.setIndeterminateTintList(ColorStateList.valueOf(accent));
        panel.addView(progress,new LinearLayout.LayoutParams(-1,dp(28)));
        detail=label(panel,"Keep this screen open during the one-time transfer.",15,muted,2);
        label(panel,"Linked books stay in their folders. Files previously imported into the app need a local copy. Your old library stays intact.",15,muted,24);
        Button cancel=new Button(this,null,android.R.attr.borderlessButtonStyle);
        cancel.setText("Cancel transfer");
        cancel.setAllCaps(false);
        cancel.setTextColor(accent);
        cancel.setOnClickListener(v -> onBackPressed());
        LinearLayout.LayoutParams params=new LinearLayout.LayoutParams(-2,-2);
        params.topMargin=dp(18);
        panel.addView(cancel,params);
        android.widget.ScrollView scroll=new android.widget.ScrollView(this);
        scroll.setFillViewport(true);
        scroll.addView(panel);
        setContentView(scroll);
    }
    @JavascriptInterface public void progress(int index,int total,boolean linked) {
        runOnUiThread(()->{
            counter.setText("Title "+index+" of "+total);
            progress.setIndeterminate(false);
            progress.setProgress(1000*(index-1)/Math.max(1,total));
            detail.setText(linked?"Restoring a folder link":"Restoring book details");
        });
    }
    @Override public void onBackPressed() { complete("Transfer cancelled. Original library preserved."); }
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        showTransfer();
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
    @JavascriptInterface public synchronized String begin(String name,long bytes) {
        if(finished || output!=null || !name.matches("library\\.json|[A-Za-z0-9_-]+\\.(?:[0-9]+|cover|record)"))return "Invalid transfer record";
        size=bytes;received=0;
        media=name.matches(".*\\.[0-9]+");
        File file=new File(directory,name);
        if(size<0 || size-file.length()>directory.getUsableSpace())
            return "Not enough space to transfer this file. Your previous library is intact.";
        try {output=new FileOutputStream(file);return "";}
        catch(Exception e){return e.toString();}
    }
    @JavascriptInterface public synchronized String chunk(String encoded) {
        if(finished||output==null)return "Transfer stopped";
        try {
            byte[] block=Base64.decode(encoded,Base64.DEFAULT);
            output.write(block);
            received+=block.length;
            long now=android.os.SystemClock.elapsedRealtime();
            if(media && (now-lastUpdate>=250 || received==size)) {
                lastUpdate=now;
                long done=received,total=size;
                runOnUiThread(()->detail.setText("Copying local file · "+Formatter.formatShortFileSize(this,done)
                    +" of "+Formatter.formatShortFileSize(this,total)));
            }
            return "";
        }
        catch(Exception e){return e.toString();}
    }
    @JavascriptInterface public synchronized String end() {
        try {
            output.close();output=null;
            return received==size?"":"Incomplete file transfer";
        } catch(Exception e){return e.toString();}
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

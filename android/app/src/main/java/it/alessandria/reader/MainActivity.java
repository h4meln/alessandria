package it.alessandria.reader;

import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.ImageDecoder;
import android.net.Uri;
import android.provider.DocumentsContract;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;

public final class MainActivity extends FlutterActivity {
    private static final int EXPORT=41, FILES=42, TREE=43;
    private MethodChannel channel;
    private ReaderSession session;
    private FolderImport files;
    private MethodChannel.Result picker;
    private File root;
    private final ExecutorService io=Executors.newSingleThreadExecutor();
    private final ExecutorService recognition=Executors.newSingleThreadExecutor();
    private final ExecutorService updates=Executors.newSingleThreadExecutor();
    volatile boolean autoInstall;
    volatile java.net.HttpURLConnection updateRequest;
    private volatile long yieldUntil;
    // The opening silence scan and compact probes share a serial I/O
    // worker. Release stale decode work on the next packet or CTC slice.
    private volatile long openingRevision, probeRevision;
    private void checkProbe(long revision) {
        if (probeRevision != revision) throw new java.util.concurrent.CancellationException();
    }
    // Touch feedback and the media service take priority over another
    // alignment slice. This hook runs only on the background worker.
    private void yieldToPlayback() {
        long left = yieldUntil - android.os.SystemClock.elapsedRealtime();
        if (left > 0) android.os.SystemClock.sleep(Math.min(350, left));
    }
    private void pauseUpdate(){
        autoInstall=false;
        java.net.HttpURLConnection request=updateRequest;
        if(request!=null && !io.isShutdown())io.execute(request::disconnect);
    }
    @Override protected void onResume(){super.onResume();AppUpdates.active(this);}
    @Override protected void onPause(){AppUpdates.inactive(this);super.onPause();}

    private void applyReaderBars() {
        WindowInsetsControllerCompat bars = WindowCompat.getInsetsController(
                getWindow(), getWindow().getDecorView());
        bars.setSystemBarsBehavior(
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        bars.hide(WindowInsetsCompat.Type.statusBars() | WindowInsetsCompat.Type.navigationBars());
    }

    @Override public void onPostResume() {
        super.onPostResume();
        // Flutter restores its default system UI on resume. Reapply the
        // current mode when returning from the system picker or Home.
        WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
        getWindow().setStatusBarContrastEnforced(false);
        getWindow().setNavigationBarContrastEnforced(false);
        applyReaderBars();
    }

    @Override public void configureFlutterEngine(FlutterEngine engine){
        super.configureFlutterEngine(engine);
        engine.getPlatformViewsController().getRegistry().registerViewFactory(
            "alessandria/wave",new PlaybackProgress.Factory(engine.getDartExecutor().getBinaryMessenger()));
        session=ReaderSession.open(this);
        files=new FolderImport(getContentResolver());
        root=new File(getFilesDir(),"reader-v1");
        channel=new MethodChannel(engine.getDartExecutor().getBinaryMessenger(),"alessandria/reader");
        channel.setMethodCallHandler(this::handle);
    }
    void emit(String event,Object data){if(channel!=null)channel.invokeMethod(event,data);}

    private void background(ExecutorService pool,MethodChannel.Result reply,Callable<Object> task){
        pool.execute(()->{
            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND);
            try{
                Object result=task.call();
                runOnUiThread(()->reply.success(result));
            }catch(Exception|LinkageError error){
                runOnUiThread(()->reply.error("reader",error.toString(),null));
            }
        });
    }
    private static String arg(MethodCall c,String key){Object val=c.argument(key);return val==null?"":val.toString();}
    private static Number number(MethodCall c,String key){Number n=c.argument(key);return n==null?0:n;}
    private File local(String name)throws IOException{
        if(!name.matches("[a-zA-Z0-9._-]+")||name.startsWith("."))throw new IOException("Invalid book path");
        return new File(root,name);
    }
    private Uri source(String source)throws IOException{
        return source.startsWith("content://")?Uri.parse(source):Uri.fromFile(local(source));
    }
    // Sample at decode time so an image tile never materializes a full photo
    // in the Flutter heap or writes a copy into the document cache.
    private byte[] imageThumbnail(String src)throws IOException{
        ImageDecoder.Source input=ImageDecoder.createSource(getContentResolver(),source(src));
        Bitmap thumbnail=ImageDecoder.decodeBitmap(input,(decoder,info,ignored)->{
            int width=info.getSize().getWidth(),height=info.getSize().getHeight();
            double scale=Math.min(1.0,384.0/Math.max(width,height));
            decoder.setTargetSize(Math.max(1,(int)(width*scale)),Math.max(1,(int)(height*scale)));
            decoder.setAllocator(ImageDecoder.ALLOCATOR_SOFTWARE);
        });
        try(ByteArrayOutputStream data=new ByteArrayOutputStream()){
            if(!thumbnail.compress(Bitmap.CompressFormat.PNG,100,data))return null;
            return data.toByteArray();
        }finally{
            thumbnail.recycle();
        }
    }
    // Render only the first page at shelf resolution. The descriptor belongs
    // to this operation and is independent of the active reader's page.
    private byte[] pdfThumbnail(String src)throws IOException{
        try(android.os.ParcelFileDescriptor fd=getContentResolver().openFileDescriptor(source(src),"r")){
            if(fd==null)return null;
            try(android.graphics.pdf.PdfRenderer pdf=new android.graphics.pdf.PdfRenderer(fd)){
                if(pdf.getPageCount()==0)return null;
                try(android.graphics.pdf.PdfRenderer.Page page=pdf.openPage(0);
                    ByteArrayOutputStream out=new ByteArrayOutputStream()){
                    double scale=384.0/Math.max(1,Math.max(page.getWidth(),page.getHeight()));
                    Bitmap bmp=Bitmap.createBitmap(Math.max(1,(int)(page.getWidth()*scale)),
                            Math.max(1,(int)(page.getHeight()*scale)),Bitmap.Config.ARGB_8888);
                    try{
                        bmp.eraseColor(android.graphics.Color.WHITE);
                        page.render(bmp,null,null,android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY);
                        return bmp.compress(Bitmap.CompressFormat.PNG,100,out)?out.toByteArray():null;
                    }finally{bmp.recycle();}
                }
            }
        }
    }

    // Only linked ZIP documents need a temporary seekable file. Enforce
    // the cap while streaming, even when a provider reports no length.
    private String cacheJacketSource(String src)throws IOException{
        final int limit=64<<20;
        File tmp=File.createTempFile("reader-jacket-",".cache",getCacheDir());
        try(InputStream input=getContentResolver().openInputStream(source(src));
            OutputStream out=new FileOutputStream(tmp)){
            if(input==null)throw new IOException("Missing book");
            byte[] buf=new byte[32768];
            int total=0,n;
            while((n=input.read(buf))!=-1){
                if((total+=n)>limit)throw new IOException("Large linked book");
                out.write(buf,0,n);
            }
            return tmp.getAbsolutePath();
        }catch(IOException|RuntimeException failure){
            tmp.delete();
            throw failure;
        }
    }
    private void handle(MethodCall call,MethodChannel.Result reply){
        String id=arg(call,"id"),src=arg(call,"src");
        try{
            switch(call.method){
            case "typingBars":
                WindowCompat.getInsetsController(getWindow(),getWindow().getDecorView())
                    .hide(WindowInsetsCompat.Type.statusBars());
                reply.success(null);return;
            case "readerBars":
                applyReaderBars();
                reply.success(null);
                return;
            case "keepScreenOn":
                int flag=android.view.WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON;
                if(Boolean.TRUE.equals(call.argument("enabled"))) getWindow().addFlags(flag);
                else getWindow().clearFlags(flag);
                reply.success(null);
                return;
            case "systemPalette":
                if(android.os.Build.VERSION.SDK_INT < 31) { reply.success(null); return; }
                reply.success(java.util.Arrays.asList(
                    getColor(android.R.color.system_accent1_600),
                    getColor(android.R.color.system_accent1_200),
                    getColor(android.R.color.system_neutral1_10),
                    getColor(android.R.color.system_neutral1_900),
                    getColor(android.R.color.system_accent2_200)));
                return;
            case "bootstrap":
                if(!root.exists() && new File(getApplicationInfo().dataDir,"app_webview").isDirectory()){
                    if(picker!=null)throw new IOException("Another transfer is running");
                    picker=reply;
                    startActivityForResult(new Intent(this,LegacyExportActivity.class),EXPORT);return;
                }
                if(!root.isDirectory()&&!root.mkdir())throw new IOException("Cannot create library");
                reply.success(root.getPath());return;
            case "external":
                if(!src.startsWith("https://github.com/h4meln/alessandria") &&
                   !src.equals("https://huggingface.co/cava-reader/cavaalign-v1"))throw new IOException("Unexpected link");
                startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(src)));
                reply.success(null);return;
            case "share":
                startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,src),null));
                reply.success(null);return;
            case "cachedSourceCount":background(io,reply,()->LibraryStorage.cachedSourceCount(this));return;
            case "cleanCache":background(io,reply,()->LibraryStorage.cleanCache(this));return;
            case "checkpoints":background(io,reply,()->LibraryStorage.checkpoints(this));return;
            case "retainSource":
                background(io,reply,()->{
                    Uri document=Uri.parse(src);
                    if(!"content".equals(document.getScheme()))return false;
                    getContentResolver().takePersistableUriPermission(document,Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    try(var fd=getContentResolver().openAssetFileDescriptor(document,"r")){
                        if(fd==null)return false;
                        if(id.isEmpty())return true;
                        File copy=local(id);
                        if(!copy.isFile() || (fd.getLength()>=0 && copy.length()!=fd.getLength()))return false;
                        try(InputStream original=new BufferedInputStream(fd.createInputStream());
                            InputStream input=new BufferedInputStream(new FileInputStream(copy))){
                            byte[] a=new byte[65536],b=new byte[65536];
                            for(int n;(n=input.read(a))!=-1;){
                                int k=0;
                                while(k<n){
                                    int r=original.read(b,k,n-k);
                                    if(r<=0)return false;
                                    k+=r;
                                }
                                if(!Arrays.equals(a,b))return false;
                            }
                            return original.read()==-1;
                        }
                    }
                });return;
            case "removeCheckpoint":background(recognition,reply,()->WhisperBridge.instance(this).removeCheckpoint(id));return;
            case "pick":
                if(picker!=null)throw new IOException("A picker is already open");
                boolean tree=Boolean.TRUE.equals(call.argument("tree"));
                Intent request=new Intent(tree?Intent.ACTION_OPEN_DOCUMENT_TREE:Intent.ACTION_OPEN_DOCUMENT)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
                if(tree && !src.isEmpty())request.putExtra(DocumentsContract.EXTRA_INITIAL_URI,Uri.parse(src));
                if(!tree)request.setType(arg(call,"type")).addCategory(Intent.CATEGORY_OPENABLE)
                    .putExtra(Intent.EXTRA_ALLOW_MULTIPLE,Boolean.TRUE.equals(call.argument("multiple")));
                picker=reply;
                startActivityForResult(request,tree?TREE:FILES);return;
            case "scan":background(io,reply,()->files.scan(src));return;
            case "pdfThumbnail":background(io,reply,()->pdfThumbnail(src));return;
            case "cacheJacketSource":background(io,reply,()->cacheJacketSource(src));return;
            case "imageThumbnail":background(io,reply,()->imageThumbnail(src));return;
            case "copy":background(io,reply,()->{files.copy(source(src),local(id));return null;});return;
            case "cache":background(io,reply,()->{
                File temp=File.createTempFile("reader-source-",".cache",getCacheDir());
                files.copy(source(src),temp);
                return temp.getAbsolutePath();
            });return;
            case "document":reply.success(FolderImport.document(src,id).toString());return;
            case "prepare":
                session.prepare(id,arg(call,"title"),source(src),number(call,"time").longValue(),number(call,"rate").doubleValue());
                reply.success(null);return;
            case "readerTouch":
                yieldUntil = android.os.SystemClock.elapsedRealtime()+350;
                reply.success(null);return;
            case "media":
                String control = arg(call, "action");
                if ("word".equals(control) || "seek".equals(control)) {
                    // An interactive word check shares the scan's single worker.
                    // Give it the next decode packet, even on the first pages.
                    if (number(call, "value").longValue() >= 164000 ||
                            Boolean.TRUE.equals(call.argument("bufferWord"))) openingRevision++;
                    probeRevision++;
                } else if ("stop".equals(control) || "back".equals(control) || "forward".equals(control)) {
                    probeRevision++;
                }
                if ("word".equals(control))
                    yieldUntil = android.os.SystemClock.elapsedRealtime()+240;
                session.command(("word".equals(control) || "seek".equals(control)) &&
                    Boolean.TRUE.equals(call.argument("bufferWord")) ? "cue" : control,
                    number(call,"value").longValue(),number(call,"serial").longValue());
                reply.success(null);return;
            case "audioChapters":
                background(io,reply,()->{
                    try(var asset=getContentResolver().openAssetFileDescriptor(source(src),"r")){
                        if(asset==null)return java.util.List.of();
                        return AudioChapters.read(asset.getLength(),(dst,offset)->{
                            try{
                                return android.system.Os.pread(asset.getFileDescriptor(),dst,0,dst.length,
                                    asset.getStartOffset()+offset);
                            }catch(android.system.ErrnoException e){throw new IOException(e);}
                        });
                    }
                });return;
            case "listeningStats":session.listeningStats(reply);return;
            case "audioPositions":
                // Use the same checkpoints as ReaderSession.prepare, including notification pauses.
                reply.success(getSharedPreferences("audio",0).getAll());
                return;
            case "resetTime":getSharedPreferences("audio",0).edit().remove(id).apply();reply.success(null);return;
            case "version":reply.success(BuildConfig.VERSION_NAME);return;
            case "updatePermission":
                startActivity(new Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:"+getPackageName())));
                reply.success(null);return;
            case "takeUpdateResult":reply.success(AppUpdates.takeResult(this));return;
            case "cancelUpdate":pauseUpdate();reply.success(null);return;
            case "checkUpdate":
                autoInstall=true;
                background(updates,reply,()->AppUpdates.check(this,Boolean.TRUE.equals(call.argument("previews")),Boolean.TRUE.equals(call.argument("manual"))));return;
            case "getAlignmentPack":
                background(io,reply,()->AlignmentPack.file(getFilesDir()).length() == AlignmentPack.SIZE);return;
            case "removeAlignmentPack":
                background(io,reply,()->AlignmentPack.remove(getFilesDir()));return;
            case "storage":background(io, reply, () -> LibraryStorage.measure(this));return;
            case "openingPauses":
                long revision = openingRevision;
                background(io, reply, () -> {
                    int start = number(call,"start").intValue();
                    if (start > 0) {
                        var info = new android.app.ActivityManager.MemoryInfo();
                        getSystemService(android.app.ActivityManager.class).getMemoryInfo(info);
                        if (info.lowMemory || getSystemService(android.os.PowerManager.class)
                                .getCurrentThermalStatus() >= android.os.PowerManager.THERMAL_STATUS_MODERATE)
                            return null;
                    }
                    try {
                        return WhisperEngine.openingPauses(this,source(src),start, ignored -> {
                            if (revision != openingRevision) throw new java.util.concurrent.CancellationException();
                        });
                    } catch (java.util.concurrent.CancellationException cancelled) { return null; }
                });return;
            case "notify":
                if(android.os.Build.VERSION.SDK_INT>=33 && !getSystemService(android.app.NotificationManager.class).areNotificationsEnabled())
                    requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"},31);
                reply.success(null);return;
            case "work":
                if(Boolean.TRUE.equals(call.argument("active"))){
                    LibraryWorkService.owner=session;LibraryWorkService.active=true;
                    startForegroundService(new Intent(this,LibraryWorkService.class));
                }else{LibraryWorkService.active=false;LibraryWorkService.owner=null;LibraryWorkService.stopWhenIdle();}
                reply.success(null);return;
            case "speech":
                long probe = probeRevision;
                background(switch (arg(call,"action")) {
                    case "ctc", "compact" -> io;
                    default -> recognition;
                },reply,()->speech(call,id,src,probe));return;
            default:reply.notImplemented();
            }
        }catch(Exception error){if(picker==reply)picker=null;reply.error("reader",error.getMessage(),null);}
    }
    private Object speech(MethodCall call,String id,String src,long revision)throws Exception{
        WhisperBridge w=WhisperBridge.instance(this);
        String clip=arg(call,"clip");
        switch(arg(call,"action")){
            case "start":
                return w.hasWork(id)||w.startDocument(id,source(src),arg(call,"language"),"cpu");
            case "paused":return w.batteryPaused();
            case "poll":return w.status(id,number(call,"cursor").intValue());
            case "clip":return w.requestPriorityClip(id,clip,number(call,"center").doubleValue(),"",Boolean.TRUE.equals(call.argument("checkWord")),Boolean.TRUE.equals(call.argument("urgent")));
            case "append":return w.appendClip(id,arg(call,"after"),clip,number(call,"center").doubleValue());
            case "drop":w.dropClips(id,clip);break;
            case "retarget":return w.retarget(id,clip,number(call,"center").doubleValue(),Boolean.TRUE.equals(call.argument("checkWord")),Boolean.TRUE.equals(call.argument("urgent")));
            case "result":return w.priorityResult(id,clip);
            case "release":w.releasePriorityClip(id,clip);break;
            case "cancel":w.pauseAndDetach(id);break;
            case "discard":w.discard(id);break;
            case "done":w.acknowledge(id);break;
            case "compact": {
                File pack = AlignmentPack.file(getFilesDir());
                if (pack.length() != AlignmentPack.SIZE) return null;
                var info = new android.app.ActivityManager.MemoryInfo();
                getSystemService(android.app.ActivityManager.class).getMemoryInfo(info);
                if (w.batteryPaused() || info.lowMemory || info.availMem < info.threshold + (88L << 20) ||
                        getSystemService(android.os.PowerManager.class).getCurrentThermalStatus() >=
                        android.os.PowerManager.THERMAL_STATUS_MODERATE) return "";
                boolean interactive = Boolean.TRUE.equals(call.argument("interactive"));
                try {
                    checkProbe(revision);
                    // Word checks unblock a user gesture. Keep this single
                    // worker below the playback thread and restore it after.
                    if (interactive) android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_DEFAULT);
                    yieldToPlayback();
                    int seconds = Boolean.TRUE.equals(call.argument("shortProbe")) ? 14 : 24;
                    var pcm = WhisperEngine.extractCtcClip(this, source(src), number(call,"center").doubleValue(),
                        seconds, ignored -> checkProbe(revision));
                    checkProbe(revision);
                    var align = Class.forName("it.alessandria.reader.CompactAlignment")
                        .getMethod("align", File.class, byte[].class, double.class, String.class, boolean.class, Runnable.class);
                    Runnable nextSlice = () -> { checkProbe(revision); yieldToPlayback(); };
                    return align.invoke(null, pack, pcm.pcm(), pcm.origin(), arg(call,"reference"),
                        Boolean.TRUE.equals(call.argument("locate")), nextSlice);
                } catch (java.util.concurrent.CancellationException cancelled) {
                    return java.util.Collections.emptyList();
                } catch (java.lang.reflect.InvocationTargetException err) {
                    if (!(err.getCause() instanceof java.util.concurrent.CancellationException)) throw err;
                    return java.util.Collections.emptyList();
                } finally {
                    if (interactive) android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_BACKGROUND);
                }
            }
            case "ctc":
                File model=new File(getFilesDir(),"italian-ctc-94009e74.onnx");
                if(!model.isFile())return null;
                android.app.ActivityManager am=getSystemService(android.app.ActivityManager.class);
                android.app.ActivityManager.MemoryInfo info=new android.app.ActivityManager.MemoryInfo();
                am.getMemoryInfo(info);
                if(w.batteryPaused() || am.isLowRamDevice() || info.lowMemory ||
                    info.availMem < info.threshold+(640L<<20) ||
                    getSystemService(android.os.PowerManager.class).getCurrentThermalStatus()>=
                    android.os.PowerManager.THERMAL_STATUS_MODERATE)return "";
                var pcm=WhisperEngine.extractCtcClip(this,source(src),number(call,"center").doubleValue());
                var align=Class.forName("it.alessandria.reader.AcousticAlignment")
                    .getMethod("align",File.class,File.class,byte[].class,double.class,String.class);
                return align.invoke(null,model,getCacheDir(),pcm.pcm(),pcm.origin(),arg(call,"reference"));
        }
        return null;
    }
    @Override protected void onActivityResult(int request,int result,Intent data){
        super.onActivityResult(request,result,data);
        if(picker==null || request<EXPORT || request>TREE)return;
        MethodChannel.Result callback=picker;picker=null;
        if(request==EXPORT){
            if(root.isDirectory()&&new File(root,"library.json").exists())callback.success(root.getPath());
            else callback.error("upgrade",data==null?"Library transfer interrupted.":data.getStringExtra("message"),null);
            return;
        }
        if(result!=RESULT_OK || data==null){callback.success(null);return;}
        background(io,callback,()->{
            if(request==TREE){
                Uri uri=data.getData();
                getContentResolver().takePersistableUriPermission(uri,Intent.FLAG_GRANT_READ_URI_PERMISSION);
                return uri.toString();
            }
            List<Map<String,Object>> rows=new ArrayList<>();
            if(data.getClipData()!=null){
                for(int i=0;i<data.getClipData().getItemCount();i++)rows.add(files.describe(data.getClipData().getItemAt(i).getUri()));
            }else if(data.getData()!=null)rows.add(files.describe(data.getData()));
            return rows;
        });
    }
    @Override protected void onStop(){if(session!=null)session.playbackCommand("save",0);super.onStop();}
    @Override public void cleanUpFlutterEngine(FlutterEngine engine){
        if(channel!=null)channel.setMethodCallHandler(null);
        channel=null;
        if(session!=null)session.detach(this);
        pauseUpdate();updates.shutdown();io.shutdown();recognition.shutdown();
        super.cleanUpFlutterEngine(engine);
    }
}



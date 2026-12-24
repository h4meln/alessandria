package it.alessandria.reader;

import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInfo;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.os.Build;
import org.json.JSONArray;
import org.json.JSONObject;
import java.io.*;
import java.net.*;
import java.util.*;
import javax.net.ssl.HttpsURLConnection;

/** An update is always an upgrade of this package, signed by the installed signer. */
public final class AppUpdates extends BroadcastReceiver {
    private static final String REPO = "h4meln/alessandria";
    private static final String API = "https://api.github.com/repos/"+REPO+"/releases?per_page=30";
    private static final long MAX = 512L << 20;
    private static final String INSTALL = "it.alessandria.reader.INSTALL_RESULT";
    private static final String RESULT = "alessandria.update";
    private static volatile MainActivity foreground;
    static void active(MainActivity owner) { foreground=owner; }
    static void inactive(MainActivity owner) { if(foreground==owner) foreground=null; }

    static int compare(String one,String two) {
        String[] a=one.split("\\."), b=two.split("\\.");
        for(int i=0;i<3;i++){
            int diff=Integer.compare(Integer.parseInt(a[i]),Integer.parseInt(b[i]));
            if(diff!=0)return diff;
        }
        return 0;
    }

    private static HttpsURLConnection connect(MainActivity owner,String address,long offset) throws IOException {
        URL url=new URL(address);
        for(int n=0;n<5;n++){
            String host=url.getHost().toLowerCase(Locale.ROOT);
            if(!url.getProtocol().equals("https") || url.getUserInfo()!=null ||
               !(host.equals("github.com") || host.equals("api.github.com") || host.endsWith(".githubusercontent.com")))
                throw new IOException("Unexpected update host");
            HttpsURLConnection c=(HttpsURLConnection)url.openConnection();
            c.setConnectTimeout(15000);
            c.setReadTimeout(20000);
            c.setUseCaches(false);
            c.setInstanceFollowRedirects(false);
            c.setRequestProperty("User-Agent","Alessandria/"+BuildConfig.VERSION_NAME);
            c.setRequestProperty("Accept-Encoding","identity");
            if(offset>0)c.setRequestProperty("Range","bytes="+offset+"-");
            if(!owner.autoInstall || foreground!=owner)throw new UpdateDownload.Paused();
            owner.updateRequest=c;
            try {
                int status=c.getResponseCode();
                if(status==200 || (offset>0 && status==206))return c;
                if(status<300||status>=400||c.getHeaderField("Location")==null)
                    throw new IOException("GitHub HTTP "+status);
                url=new URL(url,c.getHeaderField("Location"));
            } catch(IOException e){ c.disconnect(); throw e; }
            c.disconnect();
        }
        throw new IOException("Too many redirects");
    }

    static JSONObject select(JSONArray list,boolean previews,String current)throws Exception {
        JSONObject best=null;
        String version=current;
        for(int i=0;i<list.length();i++){
            JSONObject row=list.getJSONObject(i);
            String tag=row.optString("tag_name");
            if(row.optBoolean("draft") || row.optBoolean("prerelease")&&!previews ||
                !tag.matches("v[0-9]{1,6}\\.[0-9]{1,6}\\.[0-9]{1,6}") ||
                compare(tag.substring(1),version)<=0)continue;
            String name="Alessandria-"+tag.substring(1)+".apk";
            String expected="https://github.com/"+REPO+"/releases/download/"+tag+"/"+name;
            JSONArray assets=row.getJSONArray("assets");
            for(int j=0;j<assets.length();j++){
                JSONObject a=assets.getJSONObject(j);
                if(!name.equals(a.optString("name")) || !expected.equals(a.optString("browser_download_url"))
                    || !a.optString("digest").matches("sha256:[0-9a-f]{64}") || a.optLong("size")<=0 || a.optLong("size")>MAX)continue;
                best=a;
                version=tag.substring(1);
            }
        }
        return best;
    }

    private static File pending(Context context,String digest){
        File folder=context.getCacheDir();
        String name="update-"+digest.substring(7)+".apk";
        File[] old=folder.listFiles();
        if(old!=null)for(File f:old){
            if(!f.getName().equals(name) && f.getName().matches("update-[a-f0-9]{64}\\.apk")) f.delete();
        }
        return new File(folder,name);
    }

    private static void progress(MainActivity owner,String stage,String version,long bytes,long size){
        Map<String,Object> event=new HashMap<>();
        event.put("stage",stage);
        event.put("available",version);
        event.put("bytes",bytes);
        event.put("size",size);
        owner.runOnUiThread(()->{
            if(owner.autoInstall && foreground==owner)owner.emit("updateProgress",event);
        });
    }

    static synchronized Map<String,Object> check(MainActivity owner,boolean previews,boolean manual)throws Exception{
        try{
            return download(owner,previews,manual);
        }catch(IOException e){
            if(owner.autoInstall && foreground==owner && !(e instanceof UpdateDownload.Paused))throw e;
            Map<String,Object> result=new HashMap<>();
            result.put("paused",true);
            result.put("message","Update paused. Resume when the reader is idle.");
            return result;
        }finally{
            owner.updateRequest=null;
        }
    }

    // The system confirmation dialog pauses our activity. Deliver any result
    // received while it was covered, even if automatic checks are disabled.
    static String takeResult(Context ctx){
        android.content.SharedPreferences prefs=ctx.getSharedPreferences(RESULT,0);
        String message=prefs.getString("message",null);
        if(message!=null)prefs.edit().remove("message").apply();
        return message;
    }

    private static Map<String,Object> download(MainActivity owner,boolean previews,boolean manual)throws Exception{
        Context ctx=owner.getApplicationContext();
        Map<String,Object> result=new HashMap<>();
        if(!ctx.getPackageName().equals("it.alessandria.reader"))return result;
        HttpsURLConnection api=connect(owner,API,0);
        JSONObject asset;
        try(InputStream input=api.getInputStream(); ByteArrayOutputStream data=new ByteArrayOutputStream()){
            byte[] buf=new byte[16384];
            for(int n;(n=input.read(buf))!=-1;){
                if(data.size()+n>2<<20)throw new IOException("Response too large");
                data.write(buf,0,n);
            }
            asset=select(new JSONArray(data.toString("UTF-8")),previews,BuildConfig.VERSION_NAME);
        }finally{api.disconnect();}
        if(asset==null){
            result.put("message","Up to date · "+BuildConfig.VERSION_NAME);
            return result;
        }
        String version=asset.getString("name").substring("Alessandria-".length()).replace(".apk","");
        result.put("available",version);
        result.put("size",asset.getLong("size"));
        PackageManager pm=ctx.getPackageManager();
        if(!pm.canRequestPackageInstalls()){
            result.put("permission",true);
            result.put("message","Version "+version+" available. Allow updates in Android.");
            return result;
        }
        // Discovery must never create a file or an installer session. Only
        // the explicit download action can proceed beyond this point.
        if(!manual){
            result.put("message","Version "+version+" available.");
            return result;
        }
        long size=asset.getLong("size");
        String digest=asset.getString("digest");
        File file=pending(ctx,digest);
        long cache=Math.min(size,file.length());
        if(ctx.getCacheDir().getUsableSpace()<2*size-cache+(160L<<20))
            throw new IOException("Not enough free space to download and install the update.");
        String address=asset.getString("browser_download_url");
        UpdateDownload.fetch(file,size,digest,
            offset->connect(owner,address,offset),
            ()->foreground==owner && owner.autoInstall,
            (stage,bytes,total)->progress(owner,stage,version,bytes,total));
        PackageInfo incoming=pm.getPackageArchiveInfo(file.getPath(),PackageManager.GET_SIGNING_CERTIFICATES);
        PackageInfo now=pm.getPackageInfo(ctx.getPackageName(),PackageManager.GET_SIGNING_CERTIFICATES);
        if(incoming==null || !now.packageName.equals(incoming.packageName) ||
           !version.equals(incoming.versionName) || incoming.getLongVersionCode()<=now.getLongVersionCode()){
            file.delete();
            throw new IOException("Android could not verify the package identity or version. Keep the current app installed.");
        }
        if(now.signingInfo==null || incoming.signingInfo==null ||
           !Arrays.equals(incoming.signingInfo.getApkContentsSigners(),now.signingInfo.getApkContentsSigners())){
            file.delete();
            throw new IOException("The update has a different signature. Keep the current app installed.");
        }
        if(!owner.autoInstall || foreground!=owner)throw new UpdateDownload.Paused();
        progress(owner,"install",version,size,size);
        install(owner,file,size);
        file.delete();
        result.put("submitted",true);
        result.put("message","Version "+version+" sent to Android for installation.");
        return result;
    }

    private static void install(MainActivity owner,File file,long size)throws IOException {
        PackageInstaller installer=owner.getPackageManager().getPackageInstaller();
        PackageInstaller.SessionParams params=new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
        params.setAppPackageName(owner.getPackageName());
        params.setSize(size);
        if(Build.VERSION.SDK_INT>=31)params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED);
        int sessionId=installer.createSession(params);
        boolean committed=false;
        try(PackageInstaller.Session session=installer.openSession(sessionId)){
            try(InputStream input=new FileInputStream(file);OutputStream out=session.openWrite("base.apk",0,size)){
                byte[] buf=new byte[65536];
                for(int n;(n=input.read(buf))!=-1;){
                    if(!owner.autoInstall || foreground!=owner)throw new UpdateDownload.Paused();
                    out.write(buf,0,n);
                }
                session.fsync(out);
            }
            Intent callback=new Intent(owner,AppUpdates.class).setAction(INSTALL);
            int flags=PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT>=31?PendingIntent.FLAG_MUTABLE:0);
            PendingIntent reply=PendingIntent.getBroadcast(owner,sessionId,callback,flags);
            if(!owner.autoInstall || foreground!=owner)throw new IOException("Update deferred until reader is idle");
            session.commit(reply.getIntentSender());
            committed=true;
        } finally { if(!committed)installer.abandonSession(sessionId); }
    }

    @Override public void onReceive(Context ctx,Intent event) {
        if(!INSTALL.equals(event.getAction()))return;
        int status=event.getIntExtra(PackageInstaller.EXTRA_STATUS,PackageInstaller.STATUS_FAILURE);
        MainActivity activity=foreground;
        if(status==PackageInstaller.STATUS_PENDING_USER_ACTION){
            Intent prompt=event.getParcelableExtra(Intent.EXTRA_INTENT);
            if(activity!=null && prompt!=null && activity.autoInstall){
                try { activity.startActivity(prompt);return; }catch(RuntimeException ignored){}
            }
            int id=event.getIntExtra(PackageInstaller.EXTRA_SESSION_ID,-1);
            if(id>=0)try{ctx.getPackageManager().getPackageInstaller().abandonSession(id);}catch(RuntimeException ignored){}
        }
        String text=switch(status){
            case PackageInstaller.STATUS_SUCCESS -> "Update installed";
            case PackageInstaller.STATUS_FAILURE_STORAGE -> "Android needs more storage to install the update.";
            case PackageInstaller.STATUS_FAILURE_BLOCKED -> "Android blocked installation. Check the update permission in Settings.";
            case PackageInstaller.STATUS_FAILURE_INVALID -> "Android rejected the APK. Keep the current app installed.";
            case PackageInstaller.STATUS_FAILURE_CONFLICT -> "The update conflicts with the installed package or its signature. Keep the current app installed.";
            case PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "The update is incompatible with this Android version or processor.";
            case PackageInstaller.STATUS_FAILURE_ABORTED -> "Installation cancelled.";
            case PackageInstaller.STATUS_PENDING_USER_ACTION -> "Return to Settings and check again to confirm installation.";
            default -> "Android could not install this update (status "+status+").";
        };
        String reason=event.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
        if(status!=PackageInstaller.STATUS_SUCCESS && reason!=null){
            java.util.regex.Matcher m=java.util.regex.Pattern.compile("INSTALL_[A-Z0-9_]+").matcher(reason);
            if(m.find())text+=" ("+m.group()+")";
        }
        if(activity!=null)activity.emit("updateResult",text);
        else ctx.getSharedPreferences(RESULT,0).edit().putString("message",text).apply();
    }
}

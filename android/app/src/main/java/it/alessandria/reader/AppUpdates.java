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
import java.security.MessageDigest;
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

    private static HttpsURLConnection connect(String address) throws IOException {
        URL url=new URL(address);
        for(int n=0;n<5;n++){
            String host=url.getHost().toLowerCase(Locale.ROOT);
            if(!url.getProtocol().equals("https") || url.getUserInfo()!=null ||
               !(host.equals("github.com") || host.equals("api.github.com") || host.endsWith(".githubusercontent.com")))
                throw new IOException("Unexpected update host");
            HttpsURLConnection c=(HttpsURLConnection)url.openConnection();
            c.setConnectTimeout(15000);
            c.setReadTimeout(30000);
            c.setUseCaches(false);
            c.setInstanceFollowRedirects(false);
            c.setRequestProperty("User-Agent","Alessandria/"+BuildConfig.VERSION_NAME);
            c.setRequestProperty("Accept-Encoding","identity");
            try {
                int status=c.getResponseCode();
                if(status==200)return c;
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

    static synchronized Map<String,Object> check(MainActivity owner,boolean previews,boolean manual)throws Exception{
        Context ctx=owner.getApplicationContext();
        Map<String,Object> result=new HashMap<>();
        if(!ctx.getPackageName().equals("it.alessandria.reader"))return result;
        String last=ctx.getSharedPreferences(RESULT,0).getString("message","");
        if(!last.isEmpty()){
            ctx.getSharedPreferences(RESULT,0).edit().remove("message").apply();
            result.put("message",last);
            if(!manual)return result;
        }
        HttpsURLConnection api=connect(API);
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
        String version=asset.getString("name").substring(12).replace(".apk","");
        result.put("available",version);
        PackageManager pm=ctx.getPackageManager();
        if(!pm.canRequestPackageInstalls()){
            result.put("permission",true);
            result.put("message","Version "+version+" available. Allow updates in Android.");
            return result;
        }
        long size=asset.getLong("size");
        if(ctx.getCacheDir().getUsableSpace()<2*size+(100L<<20)) throw new IOException("Not enough free space");
        if(foreground!=owner || (!manual && !owner.autoInstall))return result;
        File file=new File(ctx.getCacheDir(),"alessandria-update.apk");
        MessageDigest sha=MessageDigest.getInstance("SHA-256");
        try {
            HttpsURLConnection apk=connect(asset.getString("browser_download_url"));
            try(InputStream input=apk.getInputStream(); FileOutputStream out=new FileOutputStream(file)){
                byte[] buf=new byte[65536];
                long total=0;
                for(int n;(n=input.read(buf))!=-1;){
                    if(!owner.autoInstall || foreground!=owner)throw new IOException("Update deferred until reader is idle");
                    if((total+=n)>size)throw new IOException("Incorrect download size");
                    sha.update(buf,0,n);
                    out.write(buf,0,n);
                }
                if(total!=size)throw new IOException("Incomplete update");
            }finally{apk.disconnect();}
            StringBuilder hex=new StringBuilder("sha256:");
            for(byte b:sha.digest())hex.append(String.format(Locale.ROOT,"%02x",b&255));
            if(!asset.getString("digest").equals(hex.toString()))throw new IOException("Checksum mismatch");
            PackageInfo incoming=pm.getPackageArchiveInfo(file.getPath(),PackageManager.GET_SIGNING_CERTIFICATES);
            PackageInfo now=pm.getPackageInfo(ctx.getPackageName(),PackageManager.GET_SIGNING_CERTIFICATES);
            if(incoming==null || !now.packageName.equals(incoming.packageName) ||
               !version.equals(incoming.versionName) || incoming.getLongVersionCode()<=now.getLongVersionCode() ||
               now.signingInfo==null || incoming.signingInfo==null ||
               !Arrays.equals(incoming.signingInfo.getApkContentsSigners(),now.signingInfo.getApkContentsSigners()))
                throw new IOException("Package, version or signer mismatch");
            install(owner,file,size);
            result.put("message","Sent version "+version+" to Android");
            return result;
        }finally{file.delete();}
    }

    private static void install(MainActivity owner,File file,long size)throws IOException {
        PackageInstaller installer=owner.getPackageManager().getPackageInstaller();
        PackageInstaller.SessionParams params=new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
        params.setAppPackageName(owner.getPackageName());
        params.setSize(size);
        if(Build.VERSION.SDK_INT>=31)params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED);
        int sessionId=installer.createSession(params);
        boolean committed=false;
        try(PackageInstaller.Session session=installer.openSession(sessionId)){
            try(InputStream input=new FileInputStream(file);OutputStream out=session.openWrite("base.apk",0,size)){
                byte[] buf=new byte[65536];
                for(int n;(n=input.read(buf))!=-1;)out.write(buf,0,n);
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
        String text=status==PackageInstaller.STATUS_SUCCESS?"Update installed":"Android did not install the update. Try again in Settings.";
        if(activity!=null)activity.emit("updateResult",text);
        else ctx.getSharedPreferences(RESULT,0).edit().putString("message",text).apply();
    }
}

package it.alessandria.reader;

import android.content.Context;
import android.content.Intent;
import android.media.AudioAttributes;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Looper;
import java.util.HashMap;
import java.util.Map;

// One prepared decoder. All commands (including notification controls) use
// the same media clock, independent of Flutter layout and speech recognition.
final class ReaderSession {
    private static ReaderSession shared;
    private final Context app;
    private final Handler main=new Handler(Looper.getMainLooper());
    private final Handler worker;
    private volatile MainActivity owner;
    volatile long playbackPosition, playbackDuration;
    volatile String playbackTitle="";
    volatile float speed=1;
    private volatile boolean running;
    private final ListeningStore history;
    private final ListeningMeter meter;

    void listeningStats(io.flutter.plugin.common.MethodChannel.Result result) {
        worker.post(() -> {
            meter.checkpoint();
            history.read(result);
        });
    }

    private void beginListening() {
        if (!running || seeking) return;
        long now = System.currentTimeMillis();
        meter.start(id, playbackPosition, now, android.os.SystemClock.elapsedRealtime(),
            java.util.TimeZone.getDefault().getOffset(now));
    }

    private void endListening(boolean finished) {
        long tick = android.os.SystemClock.elapsedRealtime();
        if (!seeking) meter.sample(playbackPosition, tick, speed);
        meter.stop(tick, finished);
    }

    private MediaPlayer player;
    private String id="";
    private boolean ready, wantPlay, retained, seeking;
    private long positionToSeek=-1, lastSaved, serial;
    private final Runnable tick=new Runnable(){
        public void run(){
            if(!ready || !running)return;
            if(!seeking) {
                playbackPosition=player.getCurrentPosition();
                meter.sample(playbackPosition, android.os.SystemClock.elapsedRealtime(), speed);
            }
            if(Math.abs(playbackPosition-lastSaved)>3000)save();
            signal();
            worker.postDelayed(this,owner==null?1000:160);
        }
    };
    private ReaderSession(Context app){
        this.app=app;
        history = new ListeningStore(app);
        meter = new ListeningMeter(history);
        HandlerThread thread=new HandlerThread("audiobook-clock",android.os.Process.THREAD_PRIORITY_DISPLAY);
        thread.start();
        worker=new Handler(thread.getLooper());
    }
    static synchronized ReaderSession open(MainActivity activity){
        if(shared==null)shared=new ReaderSession(activity.getApplicationContext());
        shared.owner=activity;
        return shared;
    }
    void detach(MainActivity activity){
        if(owner==activity)owner=null;
        worker.post(()->{save();if(!running && owner==null)release();});
    }
    void stopLibraryWork(){if(owner!=null)owner.emit("stopWork",null);}
    void releasePlayback(){worker.post(()->{retained=false;if(owner==null&&!running)release();});}
    boolean playing(){return running;}
    private void save(){
        if(!ready || id.isEmpty())return;
        lastSaved=playbackPosition;
        app.getSharedPreferences("audio",0).edit().putLong(id,playbackPosition).apply();
    }
    private void signal(){
        if(owner==null)return;
        Map<String,Object> value=new HashMap<>();
        value.put("id",id);value.put("ms",playbackPosition);value.put("length",playbackDuration);
        value.put("paused",!running);value.put("ready",ready);value.put("rate",(double)speed);
        value.put("starting",wantPlay && !running && !ready);
        value.put("seeking",seeking);value.put("serial",serial);
        main.post(()->{MainActivity a=owner;if(a!=null)a.emit("clock",value);});
    }
    private void notifyPlayer(){
        // Unblock the reader before issuing any notification binder calls.
        signal();
        main.post(()->{
            if(running && !retained){
                retained=true;
                PlaybackService.owner=this;
                try{app.startForegroundService(new Intent(app,PlaybackService.class));}
                catch(RuntimeException blocked){retained=false;PlaybackService.owner=null;}
            }else if(PlaybackService.current!=null)PlaybackService.current.refresh();
        });
    }
    private void release(){
        endListening(false);
        save();
        worker.removeCallbacks(tick);
        if(player!=null)player.release();
        player=null;
        id="";
        ready=running=wantPlay=seeking=false;
        positionToSeek=-1;
        playbackDuration=playbackPosition=serial=0;
        if(retained)app.stopService(new Intent(app,PlaybackService.class));
        retained=false;
    }
    private void failure(String message){
        release();signal();
        main.post(()->{if(owner!=null)owner.emit("error",message);});
    }
    private void setPlaybackSource(MediaPlayer mp, Uri uri) throws java.io.IOException {
        // Probe the same descriptor the player will use. Positional reads
        // leave its cursor untouched, including for slices from a provider.
        if ("file".equals(uri.getScheme()) || "content".equals(uri.getScheme())) {
            try (var asset = app.getContentResolver().openAssetFileDescriptor(uri, "r")) {
                if (asset != null) {
                    var fd = asset.getFileDescriptor();
                    long start = asset.getStartOffset();
                    long size = asset.getLength();
                    Mp3FrameIndex.AudioRange range = null;
                    try {
                        range = Mp3FrameIndex.linearAudio(size, (dst, offset) -> {
                            try {
                                return android.system.Os.pread(fd, dst, 0, dst.length, start + offset);
                            } catch (android.system.ErrnoException e) {
                                throw new java.io.IOException(e);
                            }
                        });
                    } catch (java.io.IOException ignored) {
                        // Pipes and some document providers lack random access.
                    }
                    if (range != null) {
                        mp.setDataSource(fd, start + range.offset(), range.length());
                    } else if (asset.getDeclaredLength() < 0) {
                        mp.setDataSource(fd);
                    } else {
                        mp.setDataSource(fd, start, size);
                    }
                    return;
                }
            }
        }
        mp.setDataSource(app, uri);
    }
    void prepare(String key, String title, Uri uri,long initial,double rate){
        worker.post(()->{
            if(key.equals(id)&&player!=null){serial=0;signal();return;}
            release();
            id=key;playbackTitle=title;speed=(float)rate;
            playbackPosition=app.getSharedPreferences("audio",0).getLong(id,initial);
            try{
                MediaPlayer p=player=new MediaPlayer();
                p.setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build());
                p.setOnErrorListener((mp,what,extra)->{if(player==mp)failure("Could not decode this audiobook.");return true;});
                p.setOnPreparedListener(mp->{
                    if(mp!=player)return;
                    ready=true;
                    playbackDuration=mp.getDuration();
                    if(playbackPosition>=playbackDuration)playbackPosition=0;
                    if(playbackPosition>0)seek(playbackPosition);
                    if(wantPlay)play();
                    signal();
                });
                p.setOnSeekCompleteListener(mp->{
                    if(mp!=player)return;
                    seeking=false;
                    if(positionToSeek>=0){
                        long next=positionToSeek;positionToSeek=-1;seek(next);return;
                    }
                    playbackPosition=mp.getCurrentPosition();beginListening();save();notifyPlayer();
                });
                p.setOnCompletionListener(mp->{
                    if(mp!=player || seeking)return;
                    running=wantPlay=false;playbackPosition=playbackDuration;endListening(true);save();notifyPlayer();
                });
                setPlaybackSource(p, uri);
                p.prepareAsync();
                signal();
            }catch(Exception e){failure("Could not open audiobook. Check file access.");}
        });
    }
    private void seek(long value){
        if (running && !seeking) endListening(false);
        playbackPosition=Math.max(0,ready?Math.min(value,playbackDuration):value);
        if(!ready)return;
        if(seeking){positionToSeek=playbackPosition;return;}
        seeking=true;
        player.seekTo(playbackPosition,MediaPlayer.SEEK_CLOSEST);
    }
    private void play(){
        wantPlay=true;
        if(!ready)return;
        if(playbackPosition>=playbackDuration)seek(0);
        player.start();
        if(speed!=1)player.setPlaybackParams(player.getPlaybackParams().setSpeed(speed));
        running=true;
        beginListening();
        worker.removeCallbacks(tick);worker.post(tick);
    }
    void playbackCommand(String command,long value){command(command,value,0);}
    void command(String cmd,long value,long sequence){
        worker.post(()->{
            if(player==null)return;
            if(sequence>0)serial=sequence;
            try{
                switch(cmd.equals("toggle")?(wantPlay?"pause":"play"):cmd){
                    case "play":play();break;
                    case "pause":
                        wantPlay=false;
                        if(ready && running){player.pause();if(!seeking)playbackPosition=player.getCurrentPosition();}
                        endListening(false);
                        running=false;save();break;
                    case "seek":seek(value);break;
                    case "cue":
                        // Seek immediately, but never start reading an unrelated
                        // passage while the requested word is being located.
                        wantPlay=false;
                        if(ready && running)player.pause();
                        endListening(false);
                        running=false;
                        seek(value);
                        break;
                    case "word":
                        seek(value);
                        if(!running)play();
                        // The completion callback publishes the new position
                        // to Android. Avoid two notification rebuilds per seek.
                        if(seeking && retained){signal();return;}
                        break;
                    case "back":seek(playbackPosition-15000);break;
                    case "forward":seek(playbackPosition+15000);break;
                    case "speed":
                        if (running && !seeking) meter.sample(player.getCurrentPosition(), android.os.SystemClock.elapsedRealtime(), speed);
                        speed=Math.min(2f,Math.max(.5f,value/1000f));
                        if(running)player.setPlaybackParams(player.getPlaybackParams().setSpeed(speed));break;
                    case "stop":release();signal();return;
                    case "save":save();return;
                }
                notifyPlayer();
            }catch(IllegalStateException e){failure("Audio is unavailable. Reopen this book.");}
        });
    }
}

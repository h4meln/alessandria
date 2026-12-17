package it.alessandria.reader;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.media.MediaMetadata;
import android.media.session.MediaSession;
import android.media.session.PlaybackState;
import android.os.IBinder;
import android.os.Handler;
import android.os.Looper;

public final class PlaybackService extends Service {
    private static final String CHANNEL = "alessandria-playback";
    static PlaybackService current;
    static ReaderSession owner;
    private MediaSession media;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable idle = this::stopSelf;

    @Override public void onCreate() {
        super.onCreate();
        current = this;
        NotificationManager manager = getSystemService(NotificationManager.class);
        manager.createNotificationChannel(new NotificationChannel(CHANNEL, "Audiobook playback", NotificationManager.IMPORTANCE_LOW));
        media = new MediaSession(this, "Alessandria");
        media.setCallback(new MediaSession.Callback() {
            @Override public void onPlay() { command("play", 0); }
            @Override public void onPause() { command("pause", 0); }
            @Override public void onStop() { command("stop", 0); }
            @Override public void onSeekTo(long position) { command("seek", position); }
            @Override public void onSkipToPrevious() { command("back", 0); }
            @Override public void onSkipToNext() { command("forward", 0); }
        });
        media.setActive(true);
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        final String action = intent == null ? null : intent.getAction();
        if (action != null) command(action, 0);
        refresh();
        return START_NOT_STICKY;
    }

    private void command(String action, long position) {
        if (owner == null) return;
        switch (action) {
            case "play": case "pause": case "toggle": case "seek": case "back": case "forward": case "stop":
                owner.playbackCommand(action, position);
                break;
            default: break;
        }
    }

    private String shownTitle;
    private long shownDuration;
    private boolean shownPlaying;
    void refresh() {
        ReaderSession session = owner;
        handler.removeCallbacks(idle);
        if (session == null) {
            startForeground(43, new Notification.Builder(this, CHANNEL).setSmallIcon(R.drawable.ic_reader)
                .setLargeIcon(android.graphics.drawable.Icon.createWithResource(this, R.drawable.launcher_art))
                .setContentTitle("Alessandria").build());
            stopSelf();
            return;
        }
        boolean playing = session.playing();
        boolean metadataChanged=!session.playbackTitle.equals(shownTitle) || shownDuration!=session.playbackDuration;
        if(metadataChanged)media.setMetadata(new MediaMetadata.Builder().putString(MediaMetadata.METADATA_KEY_TITLE, session.playbackTitle)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, session.playbackDuration).build());
        media.setPlaybackState(new PlaybackState.Builder()
            .setActions(PlaybackState.ACTION_PLAY | PlaybackState.ACTION_PAUSE | PlaybackState.ACTION_PLAY_PAUSE
                | PlaybackState.ACTION_STOP | PlaybackState.ACTION_SEEK_TO | PlaybackState.ACTION_SKIP_TO_PREVIOUS
                | PlaybackState.ACTION_SKIP_TO_NEXT)
            .setState(playing ? PlaybackState.STATE_PLAYING : PlaybackState.STATE_PAUSED,
                session.playbackPosition, playing ? session.speed : 0f).build());
        if(!metadataChanged && playing==shownPlaying){
            if(!playing)handler.postDelayed(idle,120000);
            return;
        }
        shownTitle=session.playbackTitle;
        shownDuration=session.playbackDuration;
        shownPlaying=playing;
        PendingIntent open = PendingIntent.getActivity(this, 0, new Intent(this, MainActivity.class)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE);
        media.setSessionActivity(open);
        startForeground(43, new Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_reader)
                .setLargeIcon(android.graphics.drawable.Icon.createWithResource(this, R.drawable.launcher_art)).setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentTitle(session.playbackTitle).setContentIntent(open).setOnlyAlertOnce(true)
            .setStyle(new Notification.MediaStyle().setMediaSession(media.getSessionToken()).setShowActionsInCompactView(0, 1, 2))
            .addAction(button(android.R.drawable.ic_media_previous, "Back 15 seconds", "back", 1))
            .addAction(button(playing ? android.R.drawable.ic_media_pause : android.R.drawable.ic_media_play,
                playing ? "Pause" : "Play", "toggle", 2))
            .addAction(button(android.R.drawable.ic_media_next, "Forward 15 seconds", "forward", 3))
            .addAction(button(android.R.drawable.ic_menu_close_clear_cancel, "Stop", "stop", 4))
            .build());
        if (!playing) handler.postDelayed(idle, 120000);
    }

    private Notification.Action button(int icon, String label, String action, int id) {
        PendingIntent pending = PendingIntent.getService(this, id, new Intent(this, PlaybackService.class).setAction(action),
            PendingIntent.FLAG_IMMUTABLE);
        return new Notification.Action.Builder(android.graphics.drawable.Icon.createWithResource(this, icon), label, pending).build();
    }

    @Override public void onDestroy() {
        handler.removeCallbacks(idle);
        media.release();
        current = null;
        ReaderSession session = owner;
        owner = null;
        if (session != null) session.releasePlayback();
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}

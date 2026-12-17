package it.alessandria.reader;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.os.IBinder;
import android.os.PowerManager;

public final class TranscriptionService extends Service {
    private PowerManager.WakeLock wakeLock;
    private static final String CHANNEL = "audiobook-transcription";

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && "stop".equals(intent.getAction())) {
            WhisperBridge.instance(this).cancelActive();
            return START_NOT_STICKY;
        }
        NotificationManager manager = getSystemService(NotificationManager.class);
        manager.createNotificationChannel(new NotificationChannel(CHANNEL, "Audiobook transcription",
            NotificationManager.IMPORTANCE_LOW));
        PendingIntent open = PendingIntent.getActivity(this, 0, new Intent(this, MainActivity.class)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE);
        PendingIntent stop = PendingIntent.getService(this, 41, new Intent(this, TranscriptionService.class)
            .setAction("stop"), PendingIntent.FLAG_IMMUTABLE);
        startForeground(41, new Notification.Builder(this, CHANNEL)
            .addAction(new Notification.Action.Builder(android.graphics.drawable.Icon.createWithResource(this,
                android.R.drawable.ic_menu_close_clear_cancel), "Stop", stop).build())
            .setSmallIcon(R.drawable.ic_reader)
                .setLargeIcon(android.graphics.drawable.Icon.createWithResource(this, R.drawable.launcher_art))
            .setContentTitle("Transcribing audiobook")
            .setContentText("On-device Whisper is processing audio")
            .setContentIntent(open).setOngoing(true).build());
        if (wakeLock == null) {
            wakeLock = getSystemService(PowerManager.class)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Alessandria:transcription");
            wakeLock.acquire();
        }
        WhisperBridge.instance(this).runStaged();
        return START_NOT_STICKY;
    }

    @Override public void onDestroy() {
        if (wakeLock != null && wakeLock.isHeld()) wakeLock.release();
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}

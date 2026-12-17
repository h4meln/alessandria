package it.alessandria.reader;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.os.IBinder;
import android.os.PowerManager;

public final class LibraryWorkService extends Service {
    private static final String CHANNEL = "library-work";
    static volatile boolean active;
    static volatile ReaderSession owner;
    private static LibraryWorkService running;
    private PowerManager.WakeLock wakeLock;

    static void stopWhenIdle() {
        if (!active && running != null) running.stopSelf();
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && "stop".equals(intent.getAction())) {
            ReaderSession session = owner;
            if (session != null) session.stopLibraryWork();
            return START_NOT_STICKY;
        }
        running = this;
        NotificationManager manager = getSystemService(NotificationManager.class);
        manager.createNotificationChannel(new NotificationChannel(CHANNEL, "Library processing",
            NotificationManager.IMPORTANCE_LOW));
        PendingIntent open = PendingIntent.getActivity(this, 0, new Intent(this, MainActivity.class)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE);
        PendingIntent stop = PendingIntent.getService(this, 42, new Intent(this, LibraryWorkService.class)
            .setAction("stop"), PendingIntent.FLAG_IMMUTABLE);
        startForeground(42, new Notification.Builder(this, CHANNEL).setSmallIcon(R.drawable.ic_reader)
                .setLargeIcon(android.graphics.drawable.Icon.createWithResource(this, R.drawable.launcher_art))
            .setContentTitle("Processing your library").setContentIntent(open).setOngoing(true)
            .addAction(new Notification.Action.Builder(android.graphics.drawable.Icon.createWithResource(this,
                android.R.drawable.ic_menu_close_clear_cancel), "Stop", stop).build()).build());
        if (!active) stopSelf(startId);
        else if (wakeLock == null) {
            wakeLock = getSystemService(PowerManager.class)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Alessandria:library");
            wakeLock.acquire();
        }
        return START_NOT_STICKY;
    }

    @Override public void onDestroy() {
        running = null;
        if (!active) owner = null;
        if (wakeLock != null && wakeLock.isHeld()) wakeLock.release();
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}

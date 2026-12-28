package it.alessandria.reader;

import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import io.flutter.plugin.common.MethodChannel;

// Independent of the catalog, bookmarks and resume checkpoint. A single FIFO
// keeps disk work off the playback clock, and a query observes preceding saves.
final class ListeningStore extends SQLiteOpenHelper implements ListeningMeter.Sink {
    private final ExecutorService queue = Executors.newSingleThreadExecutor();
    private final Handler main = new Handler(Looper.getMainLooper());

    ListeningStore(Context app) { super(app, "listening.db", null, 1); }

    @Override public void onCreate(SQLiteDatabase db) {
        db.execSQL("CREATE TABLE listening (session TEXT PRIMARY KEY, book TEXT NOT NULL," +
            "start INTEGER, end INTEGER, offset INTEGER, heard INTEGER, audio INTEGER, finished INTEGER)");
    }
    @Override public void onUpgrade(SQLiteDatabase db, int from, int to) {}

    @Override public void save(ListeningMeter.Sample s) {
        queue.execute(() -> {
            ContentValues row = new ContentValues();
            row.put("session", s.key());
            row.put("book", s.book());
            row.put("start", s.start());
            row.put("end", s.end());
            row.put("offset", s.offset());
            row.put("heard", s.listened());
            row.put("audio", s.audio());
            row.put("finished", s.finished());
            try {
                getWritableDatabase().replaceOrThrow("listening", null, row);
            } catch (RuntimeException error) {
                Log.w("Alessandria", "Listening checkpoint unavailable", error);
            }
        });
    }

    void read(MethodChannel.Result reply) {
        queue.execute(() -> {
            List<List<Object>> out = new ArrayList<>();
            try (Cursor c = getReadableDatabase().rawQuery(
                    "SELECT book,start,end,offset,heard,audio,finished FROM listening ORDER BY start", null)) {
                while (c.moveToNext()) {
                    out.add(java.util.Arrays.asList(c.getString(0), c.getLong(1), c.getLong(2),
                        c.getInt(3), c.getLong(4), c.getLong(5), c.getInt(6) == 1));
                }
                main.post(() -> reply.success(out));
            } catch (RuntimeException error) {
                main.post(() -> reply.error("listening", "Could not read listening history", null));
            }
        });
    }
}

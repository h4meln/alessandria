package it.alessandria.reader;

import java.util.UUID;

// Called only on the decoder thread. Each row is an absolute checkpoint, so
// re-reading the activity screen or saving on pause cannot add time twice.
final class ListeningMeter {
    record Sample(String key, String book, long start, long end, int offset,
                  long listened, long audio, boolean finished) {}
    interface Sink { void save(Sample sample); }
    private final Sink sink;
    private String key, book;
    private long start, end, heard, audio, lastSave, lastTick, lastPosition, stopped, anchor;
    private boolean playing, finished;
    private int offset;

    ListeningMeter(Sink sink) { this.sink = sink; }

    void start(String id, long position, long now, long tick, int utcOffset) {
        if (playing) return;
        if (!id.equals(book) || finished || tick - stopped > 300_000 ||
                offset != utcOffset || now < end ||
                Math.floorDiv(now + utcOffset, 86_400_000) != Math.floorDiv(start + offset, 86_400_000)) {
            book = id;
            key = UUID.randomUUID().toString();
            offset = utcOffset;
            start = end = now;
            heard = audio = lastSave = 0;
            finished = false;
        }
        anchor = now - tick;
        playing = true;
        lastTick = tick;
        lastPosition = position;
    }

    void sample(long position, long tick, float speed) {
        if (!playing) return;
        long elapsed = Math.max(0, tick - lastTick);
        // Progress bounds the count during buffering, elapsed time bounds it
        // across decoder discontinuities. A seek explicitly breaks the sample.
        long expected = Math.round(elapsed * (double)speed);
        long played = Math.min(Math.max(0, position - lastPosition), expected + 50);
        if (played > 0) {
            heard += played + 50 >= expected ? elapsed : Math.round(played / (double)speed);
            audio += played;
            end = Math.max(end, anchor + tick);
        }
        lastTick = tick;
        lastPosition = position;
        if (heard - lastSave >= 30_000) checkpoint();
    }

    void stop(long tick, boolean complete) {
        if (!playing) return;
        playing = false;
        stopped = tick;
        finished = complete;
        checkpoint();
    }

    void checkpoint() {
        if (heard == 0) return;
        sink.save(new Sample(key, book, start, end, offset, heard, audio, finished));
        lastSave = heard;
    }
}

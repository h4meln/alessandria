package it.alessandria.reader;

import java.util.ArrayList;

/** Run with javac and java -ea alongside ListeningMeter.java, without a device. */
public final class ListeningMeterTest {
    public static void main(String[] args) {
        ArrayList<ListeningMeter.Sample> rows = new ArrayList<>();
        ListeningMeter meter = new ListeningMeter(rows::add);
        long now = 1767600000000L;
        meter.start("a", 9000, now, 0, 3600000);
        meter.sample(9000, 3000, 1);
        meter.sample(39000, 33000, 1);
        assert rows.size() == 1;
        ListeningMeter.Sample first = rows.get(0);
        assert first.listened() == 30000;
        assert first.audio() == 30000;
        assert first.offset() == 3600000;
        meter.sample(54000, 43000, 1.5f);
        meter.stop(43000, false);
        meter.start("a", 900000, now + 48000, 48000, 3600000);
        meter.sample(920000, 58000, 2);
        meter.stop(58000, true);
        ListeningMeter.Sample last = rows.get(rows.size()-1);
        assert last.key().equals(first.key());
        assert last.listened() == 50000;
        assert last.audio() == 65000;
        assert last.finished();
        assert last.end() == now + 58000;
        meter.start("a", 0, now + 60000, 60000, 3600000);
        meter.sample(5000, 65000, 1);
        meter.stop(65000, false);
        ListeningMeter.Sample replay = rows.get(rows.size()-1);
        assert !replay.key().equals(first.key());
        assert replay.listened() == 5000 && !replay.finished();
        meter.start("a", 5000, now + 366000, 366000, 3600000);
        meter.sample(5500, 367000, .5f);
        meter.stop(367000, false);
        assert !rows.get(rows.size()-1).key().equals(replay.key());
        meter.start("b", 50, now + 380000, 380000, 3600000);
        meter.sample(1050, 381000, 1);
        meter.checkpoint();
        meter.checkpoint();
        assert rows.get(rows.size()-1).book().equals("b");
        assert rows.get(rows.size()-1).listened() == 1000;
        assert rows.get(rows.size()-1).equals(rows.get(rows.size()-2));
        System.out.println("Listening meter assertions passed");
    }
}

package it.alessandria.reader;

import android.content.Context;
import android.view.ContextThemeWrapper;
import android.view.LayoutInflater;
import android.view.View;

import com.google.android.material.progressindicator.BaseProgressIndicator;
import io.flutter.plugin.common.BasicMessageChannel;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.StandardMessageCodec;
import io.flutter.plugin.platform.PlatformView;
import io.flutter.plugin.platform.PlatformViewFactory;
import java.util.List;

/** Material Expressive waves for playback and app downloads. Flutter owns semantics. */
final class PlaybackProgress implements PlatformView {
    static final class Factory extends PlatformViewFactory {
        private final BinaryMessenger messenger;
        Factory(BinaryMessenger messenger) {
            super(StandardMessageCodec.INSTANCE);
            this.messenger = messenger;
        }
        @Override public PlatformView create(Context context, int id, Object args) {
            return new PlaybackProgress(context, messenger, id, (List<?>) args);
        }
    }

    private final View view;
    private final BaseProgressIndicator<?> indicator;
    private final int amplitude;
    private final BasicMessageChannel<Object> channel;
    private int active, track;

    private PlaybackProgress(Context context, BinaryMessenger messenger, int id, List<?> values) {
        Context themed = new ContextThemeWrapper(context,
            com.google.android.material.R.style.Theme_Material3_DayNight_NoActionBar);
        boolean circular = values.size() > 4 && Boolean.TRUE.equals(values.get(4));
        indicator = (BaseProgressIndicator<?>) LayoutInflater.from(themed)
            .inflate(circular ? R.layout.update_progress : R.layout.playback_progress, null, false);
        // The native linear indicator draws at the top when forced into Flutter's
        // taller platform-view slot. Let Material measure its own wave and center it.
        if (circular) view = indicator;
        else {
            var frame = new android.widget.FrameLayout(themed);
            frame.addView(indicator, new android.widget.FrameLayout.LayoutParams(
                android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
                android.view.Gravity.CENTER_VERTICAL));
            view = frame;
        }
        amplitude = indicator.getWaveAmplitude();
        indicator.setWaveSpeed(0);
        update(values);
        channel = new BasicMessageChannel<>(messenger, "alessandria/wave/"+id, StandardMessageCodec.INSTANCE);
        channel.setMessageHandler((data, reply) -> {
            update((List<?>) data);
            reply.reply(null);
        });
    }

    private void update(List<?> values) {
        int color = ((Number) values.get(1)).intValue();
        int background = ((Number) values.get(2)).intValue();
        if (active != color) indicator.setIndicatorColor(active = color);
        if (track != background) indicator.setTrackColor(track = background);
        // Reverse the travelling wave alone. The elapsed track and the
        // Flutter seek handle must continue to advance in the same direction.
        boolean playing = Boolean.TRUE.equals(values.get(3));
        int speed = playing ? -indicator.getWavelengthDeterminate() : 0;
        indicator.setWaveAmplitude(playing ? amplitude : 0);
        if (indicator.getWaveSpeed() != speed) indicator.setWaveSpeed(speed);
        indicator.setProgressCompat(((Number) values.get(0)).intValue(), false);
    }
    @Override public View getView() { return view; }
    @Override public void dispose() {
        channel.setMessageHandler(null);
        indicator.setWaveSpeed(0);
    }
}

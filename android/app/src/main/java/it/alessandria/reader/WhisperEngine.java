package it.alessandria.reader;

import android.content.Context;
import android.media.AudioFormat;
import android.media.MediaCodec;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.os.SystemClock;
import org.json.JSONArray;
import org.json.JSONObject;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.StandardCopyOption;

final class WhisperEngine {
    private static final int SAMPLE_RATE = 16000;
    private static final int FIRST_WINDOW_SAMPLES = 12 * SAMPLE_RATE;
    private static final int WINDOW_SAMPLES = 28 * SAMPLE_RATE;
    private static final long ALIGNMENT_WINDOW_US = 24_000_000;
    private static final long SHORT_AUDIO_US = 48_000_000;
    private static final double[] ALIGNMENT_POINTS = {0, .25, .5, .75, 1};
    private static final String MODEL = "whisper/ggml-tiny-q5_1.bin";
    private static final long MODEL_SIZE = 32152673L;

    interface Progress {
        void update(int percent) throws IOException;
        default void decoded(long samples) {}
    }
    interface PriorityWork {
        boolean run(long handle, boolean checksOnly);
    }

    private static final class Native {
        static { System.loadLibrary("alessandria_whisper"); }
        static native String gpu();
        static native long load(String model, boolean gpu) throws IOException;
        static native byte[] infer(long handle, float[] samples, int count, String language, int threads) throws IOException;
        static native void release(long handle);
    }

    private WhisperEngine() {}

    static String gpu() {
        try {
            String name = Native.gpu();
            String normalized = name.toLowerCase(java.util.Locale.ROOT);
            return normalized.contains("swiftshader") || normalized.contains("llvmpipe") ? "" : name;
        } catch (RuntimeException | LinkageError unavailable) { return ""; }
    }

    private static File prepareModel(Context context) throws IOException {
        File model = new File(context.getFilesDir(), "ggml-tiny-q5_1.bin");
        if (model.length() != MODEL_SIZE) {
            File temporary = File.createTempFile("whisper-model-", ".bin", context.getFilesDir());
            try (InputStream source = context.getAssets().open(MODEL)) {
                Files.copy(source, temporary.toPath(), StandardCopyOption.REPLACE_EXISTING);
                if (temporary.length() != MODEL_SIZE) throw new IOException("The bundled model is incomplete.");
                Files.move(temporary.toPath(), model.toPath(), StandardCopyOption.REPLACE_EXISTING);
            } finally {
                temporary.delete();
            }
        }
        return model;
    }

    static JSONObject transcribe(Context context, File audio, android.net.Uri document, File checkpointPath, String language, boolean gpu, int threads, Progress progress,
            java.util.function.Consumer<JSONObject> preview, PriorityWork priority) throws Exception {
        File model = prepareModel(context);
        long size = audio == null ? -1 : audio.length();
        if (document != null) {
            try (var descriptor = context.getContentResolver().openAssetFileDescriptor(document, "r")) {
                if (descriptor == null) throw new IOException("Audiobook file is unavailable.");
                size = descriptor.getLength();
            }
        }
        // Opening a moved or inaccessible document can throw. Allocate the
        // native model only once every exit path is covered by release().
        long handle = Native.load(model.getAbsolutePath(), gpu);
        try (WhisperCheckpoint checkpoint = new WhisperCheckpoint(checkpointPath, size, language)) {
            SegmentWindow window = new SegmentWindow(handle, language, threads, progress, preview, checkpoint);
            window.priority = priority;
            window.power = (android.os.PowerManager)context.getSystemService(Context.POWER_SERVICE);
            decode(audio, context, document, window, Double.NaN, Double.NaN, 0);
            window.flush();
            return new JSONObject().put("segments", window.segments);
        } finally {
            Native.release(handle);
        }
    }

    static JSONObject sampleForAlignment(Context context, File audio, String language, boolean gpu, int threads, Progress progress)
            throws Exception {
        long handle = Native.load(prepareModel(context).getAbsolutePath(), gpu);
        JSONArray segments = new JSONArray();
        double duration = 0;
        try {
            for (int index = 0; index < ALIGNMENT_POINTS.length; index++) {
                int baseProgress = index * 100 / ALIGNMENT_POINTS.length;
                SegmentWindow window = new SegmentWindow(handle, language, threads,
                    percent -> progress.update(baseProgress + percent / ALIGNMENT_POINTS.length),
                    segments::put, null);
                decode(audio, null, null, window, ALIGNMENT_POINTS[index], Double.NaN, 0);
                window.flush();
                duration = window.mediaDuration;
                if (duration <= SHORT_AUDIO_US / 1_000_000.0) break;
            }
            progress.update(100);
            return new JSONObject().put("segments", segments).put("duration", duration).put("sampled", true);
        } finally {
            Native.release(handle);
        }
    }

    static JSONObject transcribeWindow(Context context, File audio, android.net.Uri document, String language,
            boolean gpu, int threads, Progress progress, double center, int seconds) throws Exception {
        long handle = Native.load(prepareModel(context).getAbsolutePath(), gpu);
        try {
            SegmentWindow window = new SegmentWindow(handle, language, threads, progress, segment -> {}, null);
            window.firstChunkSize = WINDOW_SAMPLES;
            decode(audio, context, document, window, Double.NaN, center, seconds);
            window.flush();
            return new JSONObject().put("segments", window.segments).put("pauses", window.pauses);
        } finally { Native.release(handle); }
    }

    record CtcClip(byte[] pcm, double origin) {}

    // Reuse a single buffer for three opening windows. The zero handle
    // collects only the amplitude envelope. No inference or PCM export.
    static String openingPauses(Context context, android.net.Uri document, int startSeconds, Progress progress) throws Exception {
        SegmentWindow window = new SegmentWindow(0, "", 1, progress, ignored -> {}, null);
        window.firstChunkSize = WINDOW_SAMPLES;
        try {
            decode(null, context, document, window, Double.NaN, startSeconds + 42, 84);
            window.flush();
        } catch (java.util.concurrent.CancellationException cancelled) {
            // Retain already completed windows for this opening. Do not mark
            // an interrupted scan as a complete pause map on disk.
            if (startSeconds != 0 || window.pauses.length() == 0) throw cancelled;
            return new JSONObject().put("partial", window.pauses).toString();
        }
        return window.pauses.toString();
    }

    static JSONObject priorityClip(long handle, Context context, File audio, android.net.Uri document,
            String language, int threads, Progress progress, double center, byte[] pcm, int seconds) throws Exception {
        SegmentWindow window = new SegmentWindow(handle, language, threads, progress, ignored -> {}, null);
        window.firstChunkSize = WINDOW_SAMPLES;
        window.collectPauses = true;
        window.power = (android.os.PowerManager)context.getSystemService(Context.POWER_SERVICE);
        if (pcm == null) {
            decode(audio, context, document, window, Double.NaN, center, seconds);
        } else {
            java.nio.ShortBuffer samples = java.nio.ByteBuffer.wrap(pcm).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer();
            while (samples.hasRemaining()) window.sample(samples.get() / 32768f, SAMPLE_RATE);
        }
        window.flush();
        return new JSONObject().put("segments", window.segments).put("pauses", window.pauses);
    }

    static CtcClip extractCtcClip(Context context, android.net.Uri document, double center) throws Exception {
        return extractCtcClip(context, document, center, 24, ignored -> {});
    }

    static CtcClip extractCtcClip(Context context, android.net.Uri document, double center, int seconds, Progress progress) throws Exception {
        SegmentWindow window = new SegmentWindow(0, "", 1, progress, ignored -> {}, null);
        window.clipPcm = new java.io.ByteArrayOutputStream();
        decode(null, context, document, window, Double.NaN, center, seconds);
        window.flush();
        return new CtcClip(window.clipPcm.toByteArray(), window.origin + window.clipSkip / (double) SAMPLE_RATE);
    }

    private static void decode(File audio, Context context, android.net.Uri document,
            SegmentWindow window, double sampleAtFraction, double center, int seconds) throws Exception {
        MediaExtractor extractor = new MediaExtractor();
        MediaCodec decoder = null;
        boolean started = false;
        try {
            if (document == null) extractor.setDataSource(audio.getAbsolutePath());
            else extractor.setDataSource(context, document, null);
            MediaFormat source = null;
            for (int index = 0; index < extractor.getTrackCount(); index++) {
                MediaFormat candidate = extractor.getTrackFormat(index);
                String mime = candidate.getString(MediaFormat.KEY_MIME);
                if (mime != null && mime.startsWith("audio/")) {
                    extractor.selectTrack(index);
                    source = candidate;
                    break;
                }
            }
            if (source == null) throw new IOException("The file has no supported audio track.");
            long durationUs = source.containsKey(MediaFormat.KEY_DURATION) ? source.getLong(MediaFormat.KEY_DURATION) : 0;
            window.mediaDuration = durationUs / 1_000_000.0;
            window.duration = window.mediaDuration;
            if (window.checkpoint != null && window.replay > 60L * SAMPLE_RATE) {
                skipCheckpointPackets(extractor, source, window);
            }
            long sampleEnd = Long.MAX_VALUE;
            boolean frameClock = false;
            boolean ranged = false;
            if (Double.isFinite(sampleAtFraction) || Double.isFinite(center)) {
                boolean targeted = Double.isFinite(center);
                long length = targeted ? seconds * 1_000_000L : durationUs <= SHORT_AUDIO_US ? SHORT_AUDIO_US
                    : Math.min(ALIGNMENT_WINDOW_US, durationUs / (ALIGNMENT_POINTS.length + 2));
                long start = targeted
                    ? Math.max(0, Math.min(Math.round(center * 1_000_000) - length / 2, Math.max(0, durationUs - length)))
                    : Math.round(Math.max(0, durationUs - length) * sampleAtFraction);
                // Decode the opening sequentially to avoid inaccurate seek
                // positions in MP3 files lacking a reliable seek index.
                boolean fromStart = window.clipPcm != null && start < 180_000_000;
                frameClock = start > 0 && "audio/mpeg".equals(source.getString(MediaFormat.KEY_MIME)) &&
                    extractor.getSampleTime() == 0 && source.containsKey(MediaFormat.KEY_SAMPLE_RATE);
                if (frameClock) {
                    window.replay = Math.round(start * (SAMPLE_RATE / 1_000_000.0));
                    MediaExtractor range = targeted ? indexedClip(context, document, audio, extractor,
                            source.getInteger(MediaFormat.KEY_SAMPLE_RATE), window) : null;
                    if (range != null) {
                        extractor.release();
                        extractor = range;
                        ranged = true;
                        if (android.util.Log.isLoggable("ReaderSeek",android.util.Log.DEBUG))
                            android.util.Log.d("ReaderSeek","Verified frame index");
                    } else if (window.replay > 8L * SAMPLE_RATE) {
                        skipCheckpointPackets(extractor, source, window);
                    }
                } else if (start > 0 && !fromStart) {
                    extractor.seekTo(start, MediaExtractor.SEEK_TO_CLOSEST_SYNC);
                } else if (fromStart) {
                    window.clipSkip = Math.round(start * (SAMPLE_RATE / 1_000_000.0));
                }
                long actual = frameClock ? start : Math.max(0, extractor.getSampleTime());
                window.origin = actual / 1_000_000.0;
                window.duration = length / 1_000_000.0;
                sampleEnd = (ranged ? window.replay * 1000000L / SAMPLE_RATE :
                        fromStart ? start : actual) + length;
            }
            decoder = MediaCodec.createDecoderByType(source.getString(MediaFormat.KEY_MIME));
            decoder.configure(source, null, null, 0);
            decoder.start();
            started = true;
            boolean firstPcm = true;
            boolean inputEnded = false;
            boolean outputEnded = false;
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            PcmFormat pcm = new PcmFormat(source);
            long lastOutput = SystemClock.elapsedRealtime();
            while (!outputEnded) {
                window.checkProgress();
                // A tap may supersede an in-flight check. Still allow the
                // following three clips before the next checkpoint window.
                long consumed = window.processed - window.replay;
                if (window.priority != null) {
                    boolean checksOnly = consumed < window.nextPriority;
                    if ((!checksOnly || window.extraChecks < 4) &&
                            window.priority.run(window.handle, checksOnly)) {
                        if (checksOnly) window.extraChecks++;
                        else {
                            // The first checkpoint is only 12 seconds. Waiting
                            // for 28 would also force the next full batch.
                            window.nextPriority = consumed + (window.processed == 0
                                    ? window.firstChunkSize : WINDOW_SAMPLES);
                            window.extraChecks = 0;
                        }
                        // Time spent on inference is not a decoder output stall.
                        lastOutput = SystemClock.elapsedRealtime();
                    }
                }
                if (!inputEnded) {
                    int index = decoder.dequeueInputBuffer(10000);
                    if (index >= 0) {
                        ByteBuffer buffer = decoder.getInputBuffer(index);
                        buffer.clear();
                        int size = extractor.getSampleTime() >= sampleEnd ? -1 : extractor.readSampleData(buffer, 0);
                        inputEnded = size < 0;
                        decoder.queueInputBuffer(index, 0, Math.max(0, size),
                            inputEnded ? 0 : Math.max(0, extractor.getSampleTime()),
                            inputEnded ? MediaCodec.BUFFER_FLAG_END_OF_STREAM : 0);
                        if (!inputEnded) extractor.advance();
                    }
                }
                int index = decoder.dequeueOutputBuffer(info, 10000);
                if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    pcm = new PcmFormat(decoder.getOutputFormat());
                    if (!firstPcm || pcm.rate != source.getInteger(MediaFormat.KEY_SAMPLE_RATE)) window.phase = 0;
                    window.weighted = 0;
                } else if (index >= 0) {
                    try {
                        if (info.size > 0 && (info.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                            ByteBuffer data = decoder.getOutputBuffer(index).order(ByteOrder.nativeOrder());
                            data.position(info.offset);
                            data.limit(info.offset + info.size);
                            if (firstPcm && Double.isFinite(center)) {
                                if (!frameClock) window.origin = Math.max(0, info.presentationTimeUs) / 1_000_000.0;
                                window.collectPauses = true;
                            }
                            firstPcm = false;
                            pcm.read(data, window);
                        }
                    } finally {
                        decoder.releaseOutputBuffer(index, false);
                    }
                    lastOutput = SystemClock.elapsedRealtime();
                    outputEnded = (info.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0;
                } else if (SystemClock.elapsedRealtime() - lastOutput > 30000) {
                    throw new IOException("The Android audio decoder stopped responding.");
                }
            }
        } finally {
            try {
                if (decoder != null) {
                    try {
                        if (started) decoder.stop();
                    } finally {
                        decoder.release();
                    }
                }
            } finally {
                extractor.release();
            }
        }
    }

    private static final class PcmFormat {
        final int channels, rate, encoding, bytes;

        PcmFormat(MediaFormat format) throws IOException {
            channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
            rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE);
            encoding = format.containsKey(MediaFormat.KEY_PCM_ENCODING)
                ? format.getInteger(MediaFormat.KEY_PCM_ENCODING) : AudioFormat.ENCODING_PCM_16BIT;
            if (encoding == AudioFormat.ENCODING_PCM_FLOAT) bytes = Float.BYTES;
            else if (encoding == AudioFormat.ENCODING_PCM_16BIT) bytes = Short.BYTES;
            else throw new IOException("The Android audio decoder returned an unsupported PCM format.");
            if (channels < 1 || rate < 1) throw new IOException("Invalid Android audio format.");
        }

        void read(ByteBuffer data, SegmentWindow window) throws Exception {
            while (data.remaining() >= channels * bytes) {
                float mixed = 0;
                for (int channel = 0; channel < channels; channel++) {
                    mixed += encoding == AudioFormat.ENCODING_PCM_FLOAT ? data.getFloat() : data.getShort() / 32768.0f;
                }
                window.sample(mixed / channels, rate);
            }
        }
    }

    // For targeted MP3 windows only, open a verified byte range on the
    // same local file. Non-seekable or unusual sources use the original walk.
    private static MediaExtractor indexedClip(Context context, android.net.Uri uri, File audio,
            MediaExtractor original, int rate, SegmentWindow window) {
        if (rate <= 0 || window.replay < 60L * SAMPLE_RATE) return null;
        int samples = rate >= 32000 ? 1152 : 576;
        long frame = (window.replay - 2L * SAMPLE_RATE) * rate / SAMPLE_RATE / samples;
        if (frame < 1 || frame > Integer.MAX_VALUE) return null;
        MediaExtractor range = null;
        try (var descriptor = uri == null
                ? android.os.ParcelFileDescriptor.open(audio, android.os.ParcelFileDescriptor.MODE_READ_ONLY)
                : context.getContentResolver().openFileDescriptor(uri, "r")) {
            if (descriptor == null) return null;
            var stat = android.system.Os.fstat(descriptor.getFileDescriptor());
            if (!android.system.OsConstants.S_ISREG(stat.st_mode) || stat.st_size <= 4096) return null;
            String key = stat.st_dev + "/" + stat.st_ino + "/" + stat.st_size + "/" + stat.st_mtime;
            var packet = ByteBuffer.allocate(4096);
            if (original.getSampleSize() > packet.capacity() || original.readSampleData(packet,0) < 24) return null;
            Mp3FrameIndex.Position pos;
            try (var stream = new android.os.ParcelFileDescriptor.AutoCloseInputStream(descriptor.dup())) {
                pos = Mp3FrameIndex.find(stream.getChannel(),key,rate,(int)frame,
                        java.util.Arrays.copyOf(packet.array(),24),window::checkProgress);
            }
            if (pos == null) return null;
            range = new MediaExtractor();
            range.setDataSource(descriptor.getFileDescriptor(),pos.offset(),stat.st_size-pos.offset());
            if (range.getTrackCount() != 1) return null;
            var format = range.getTrackFormat(0);
            if (!"audio/mpeg".equals(format.getString(MediaFormat.KEY_MIME)) ||
                    format.getInteger(MediaFormat.KEY_SAMPLE_RATE) != rate) return null;
            range.selectTrack(0);
            packet.clear();
            if (range.getSampleTime()!=0 || range.getSampleSize()>packet.capacity() ||
                    range.readSampleData(packet,0)<24 ||
                    !java.util.Arrays.equals(pos.prefix(), java.util.Arrays.copyOf(packet.array(),24))) return null;
            window.replay -= pos.samples()*SAMPLE_RATE/rate;
            window.phase = (int)(pos.samples()*SAMPLE_RATE%rate);
            MediaExtractor verified = range;
            range = null;
            return verified;
        } catch (java.util.concurrent.CancellationException cancelled) {
            throw cancelled;
        } catch (Exception unsupported) {
            return null;
        } finally {
            if (range != null) range.release();
        }
    }

    // MP3 VBR seek tables can land on a different word. Walk frame headers in
    // source order and skip decoding already checkpointed PCM. Retain eight
    // seconds for decoder warm-up. Other formats use the original PCM replay.
    private static void skipCheckpointPackets(MediaExtractor extractor, MediaFormat source, SegmentWindow window) throws IOException {
        if (!"audio/mpeg".equals(source.getString(MediaFormat.KEY_MIME)) ||
            !source.containsKey(MediaFormat.KEY_SAMPLE_RATE) || extractor.getSampleTime() != 0) return;
        int rate = source.getInteger(MediaFormat.KEY_SAMPLE_RATE);
        if (rate <= 0) return;
        int frame = rate >= 32000 ? 1152 : 576;
        long limit = (window.replay - 8L * SAMPLE_RATE) * rate / SAMPLE_RATE;
        long samples = 0;
        while (samples + frame <= limit) {
            if (!extractor.advance()) { extractor.seekTo(0, MediaExtractor.SEEK_TO_PREVIOUS_SYNC); return; }
            samples += frame;
            // Verify the frame clock continuously; never use a duration/size estimate.
            if (Math.abs(extractor.getSampleTime() - samples * 1000000L / rate) > 1000) {
                extractor.seekTo(0, MediaExtractor.SEEK_TO_PREVIOUS_SYNC);
                return;
            }
            if ((samples / frame & 4095) == 0) window.checkProgress();
        }
        window.replay -= samples * SAMPLE_RATE / rate;
        window.phase = (int)(samples * SAMPLE_RATE % rate);
    }

    private static final class SegmentWindow {
        final long handle;
        final String language;
        final Progress progress;
        final JSONArray segments;
        final WhisperCheckpoint checkpoint;
        PriorityWork priority;
        android.os.PowerManager power;
        long nextPriority;
        int extraChecks;
        long replay;
        final float[] samples = new float[WINDOW_SAMPLES];
        final int threads;
        final java.util.function.Consumer<JSONObject> preview;
        int count, phase;
        int firstChunkSize = FIRST_WINDOW_SAMPLES;
        long processed, clipSkip;
        java.io.ByteArrayOutputStream clipPcm;
        boolean collectPauses;
        JSONArray pauses = new JSONArray();
        double duration, mediaDuration, origin;
        float weighted, peak;

        SegmentWindow(long handle, String language, int threads, Progress progress,
                java.util.function.Consumer<JSONObject> preview, WhisperCheckpoint checkpoint) throws Exception {
            this.checkpoint = checkpoint;
            segments = checkpoint == null ? new JSONArray() : checkpoint.segments;
            replay = processed = checkpoint == null ? 0 : checkpoint.samples;
            for (int i = 0; i < segments.length(); i++) preview.accept(segments.getJSONObject(i));
            this.threads = threads;
            this.preview = preview;
            this.handle = handle;
            this.language = language;
            this.progress = progress;
        }

        void sample(float value, int rate) throws Exception {
            int remaining = SAMPLE_RATE;
            while (remaining > 0) {
                int weight = Math.min(remaining, rate - phase);
                weighted += value * weight;
                phase += weight;
                remaining -= weight;
                if (phase == rate) {
                    float output = weighted / rate;
                    phase = 0;
                    weighted = 0;
                    if (replay > 0) {
                        replay--;
                        continue;
                    }
                    samples[count++] = output;
                    peak = Math.max(peak, Math.abs(output));
                    if (count == (processed == 0 ? firstChunkSize : samples.length)) flush();
                }
            }
        }

        void flush() throws Exception {
            if (count == 0) return;
            checkProgress();
            if (clipPcm != null) {
                for (int i = (int) Math.min(count, Math.max(0, clipSkip - processed)); i < count; i++) {
                    int value = Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767);
                    clipPcm.write(value & 255);
                    clipPcm.write((value >> 8) & 255);
                }
                processed += count;
                count = 0;
                peak = 0;
                return;
            }
            JSONArray batch = new JSONArray();
            // Reuse the decoded PCM. Keep each envelope with its own checkpoint
            // batch so retries use the same source clock and bounded storage.
            if (collectPauses || checkpoint != null) recordPauses();
            if (handle != 0 && peak >= 0.001f) {
                double offset = origin + processed / (double) SAMPLE_RATE;
                int length = Math.max(count, SAMPLE_RATE);
                if (length > count) java.util.Arrays.fill(samples, count, length, 0);
                int effectiveThreads = threads;
                if (power != null && (power.isPowerSaveMode() ||
                    power.getCurrentThermalStatus() >= android.os.PowerManager.THERMAL_STATUS_MODERATE)) {
                    effectiveThreads = 1;
                }
                String result = new String(Native.infer(handle, samples, length, language, effectiveThreads), StandardCharsets.UTF_8);
                batch = new JSONArray(result);
                for (int index = 0; index < batch.length(); index++) {
                    JSONObject segment = batch.getJSONObject(index);
                    offsetTimes(segment, offset);
                    JSONArray words = segment.getJSONArray("words");
                    for (int word = 0; word < words.length(); word++) offsetTimes(words.getJSONObject(word), offset);

                }
            }
            if (checkpoint != null) {
                if (batch.length() > 0 && pauses.length() > 0) {
                    batch.getJSONObject(0).put("pauses", pauses);
                }
                pauses = new JSONArray();
                checkpoint.append(processed + count, batch);
            }
            for (int i = 0; i < batch.length(); i++) {
                JSONObject segment = batch.getJSONObject(i);
                segments.put(segment);
                preview.accept(segment);
            }
            processed += count;
            count = 0;
            peak = 0;
            checkProgress();
        }

        // A 20 ms RMS envelope detects sustained quiet in decoded audio.
        // Keep a conservative floor so quiet speech is not treated as silence.
        private void recordPauses() throws Exception {
            int frame = SAMPLE_RATE / 50;
            double floor = Math.max(.001, peak * .015);
            int quiet = -1;
            for (int i = 0; i + frame <= count; i += frame) {
                double square = 0;
                for (int j = i; j < i + frame; j++) square += samples[j] * samples[j];
                boolean silent = square < frame * floor * floor;
                if (silent && quiet < 0) quiet = i;
                if ((!silent || i + 2 * frame > count) && quiet >= 0) {
                    int end = silent ? i + frame : i;
                    if (end - quiet >= SAMPLE_RATE / 4) pauses.put(new JSONArray()
                        .put(origin + (processed + quiet) / (double) SAMPLE_RATE)
                        .put(origin + (processed + end) / (double) SAMPLE_RATE));
                    quiet = -1;
                }
            }
        }

        void checkProgress() throws IOException {
            progress.decoded(processed);
            progress.update(duration > 0 ? Math.min(99, (int) (100 * processed / SAMPLE_RATE / duration)) : 0);
        }

        private void offsetTimes(JSONObject item, double offset) throws Exception {
            double end = count / (double) SAMPLE_RATE;
            item.put("start", Math.min(item.getDouble("start"), end) + offset);
            item.put("end", Math.min(item.getDouble("end"), end) + offset);
        }
    }
}

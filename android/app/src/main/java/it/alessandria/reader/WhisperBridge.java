package it.alessandria.reader;

import android.app.ActivityManager;
import android.content.Context;
import android.content.Intent;
import android.content.BroadcastReceiver;
import android.content.IntentFilter;
import android.os.BatteryManager;
import android.os.StatFs;
import org.json.JSONArray;
import java.util.ArrayList;
import java.util.List;
import android.util.Base64;
import android.util.AtomicFile;
import java.nio.charset.StandardCharsets;
import android.webkit.JavascriptInterface;
import org.json.JSONObject;
import java.io.BufferedOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

final class WhisperBridge {
    private static final int MAX_BLOCK = 300000;
    private final Context context;
    private final ExecutorService worker = Executors.newSingleThreadExecutor(task -> new Thread(() -> {
        // A single worker still needs enough CPU to make progress while
        // rendering and decoding on two-core devices.
        android.os.Process.setThreadPriority(threads(false)==1?5:android.os.Process.THREAD_PRIORITY_BACKGROUND);
        task.run();
    }, "Whisper worker"));
    private Job job;
    private String gpu;
    private volatile boolean lowBattery;
    private static WhisperBridge instance;

    static synchronized WhisperBridge instance(Context context) {
        if (instance == null) instance = new WhisperBridge(context);
        return instance;
    }

    private WhisperBridge(Context context) {
        this.context = context.getApplicationContext();
        BroadcastReceiver battery = new BroadcastReceiver() {
            @Override public void onReceive(Context ignored, Intent state) { updateBattery(state); }
        };
        updateBattery(this.context.registerReceiver(battery, new IntentFilter(Intent.ACTION_BATTERY_CHANGED)));
        File[] abandoned = this.context.getCacheDir().listFiles((directory, name) -> name.startsWith("whisper-audio-"));
        if (abandoned != null) for (File file : abandoned) file.delete();
    }

    private void updateBattery(Intent state) {
        if (state == null) return;
        int level = state.getIntExtra(BatteryManager.EXTRA_LEVEL, -1);
        int scale = state.getIntExtra(BatteryManager.EXTRA_SCALE, 0);
        lowBattery = state.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) == 0
            && level >= 0 && scale > 0 && level * 100 <= scale * 15;
    }

    @JavascriptInterface public boolean batteryPaused() { return lowBattery; }

    private void awaitPower(Job current) throws IOException {
        while (lowBattery && !current.cancelled) {
            try { Thread.sleep(750); }
            catch (InterruptedException interrupted) {
                Thread.currentThread().interrupt();
                throw new IOException("Transcription interrupted", interrupted);
            }
        }
        if (current.cancelled) throw new IOException("Transcription canceled.");
    }

    @JavascriptInterface public synchronized String begin(String id, String language, long size, String backend) {
        if (job != null && job.output != null) {
            job.cleanup();
            job = null;
        }
        if (job != null || !validId(id) || !language.matches("[a-z]{0,8}") || size <= 0) {
            return "Could not start an on-device transcription job.";
        }
        if (size > context.getCacheDir().getUsableSpace()) return "Free device storage for the temporary audio copy.";
        if (!"cpu".equals(backend) && !"auto".equals(backend) && !"gpu".equals(backend)) return "Invalid Whisper backend.";
        boolean hasGpu = !"cpu".equals(backend) && !gpuName().isEmpty();
        if ("gpu".equals(backend) && !hasGpu) return "This Android build found no supported Vulkan GPU. Choose Auto or Multicore CPU.";
        Job next = new Job(id, language, size, threads(true), hasGpu, "auto".equals(backend));
        try {
            next.input = File.createTempFile("whisper-audio-", ".audio", context.getCacheDir());
            next.output = new BufferedOutputStream(new FileOutputStream(next.input));
            job = next;
            return null;
        } catch (IOException error) {
            next.cleanup();
            return "Could not create the temporary audio copy.";
        }
    }

    @JavascriptInterface public synchronized boolean append(String id, String data) {
        Job current = matching(id);
        if (current == null || current.output == null || data.length() > MAX_BLOCK) return false;
        try {
            byte[] bytes = Base64.decode(data, Base64.NO_WRAP);
            if (bytes.length > current.size - current.written) return false;
            current.output.write(bytes);
            current.written += bytes.length;
            return true;
        } catch (IOException | IllegalArgumentException error) {
            return false;
        }
    }

    @JavascriptInterface public synchronized boolean start(String id) {
        return start(id, false);
    }

    @JavascriptInterface public synchronized boolean startSampled(String id) {
        return start(id, true);
    }

    @JavascriptInterface public synchronized boolean startWindow(String id, double center, int seconds) {
        Job current = matching(id);
        if (current == null || !validWindow(center, seconds)) return false;
        current.center = center;
        current.windowSeconds = seconds;
        return start(id, false);
    }

    private File windowInput;
    private String windowBook;

    @JavascriptInterface public synchronized void retainWindowInput(String id, String book) {
        Job current = matching(id);
        if (current == null || !validId(book) || current.input == null || current.written != current.size) return;
        if (windowBook != null) releaseWindowInput(windowBook);
        windowBook = book;
        windowInput = current.input;
        current.keepInput = true;
    }

    @JavascriptInterface public synchronized void releaseWindowInput(String book) {
        if (!book.equals(windowBook)) return;
        if (job != null && windowInput.equals(job.input) && job.running) job.keepInput = false;
        else windowInput.delete();
        windowInput = null;
        windowBook = null;
    }

    @JavascriptInterface public synchronized boolean startSavedWindow(String id, String book, String language,
            String backend, double center, int seconds) {
        if (!book.equals(windowBook) || windowInput == null || !windowInput.isFile()) return false;
        return startSourceWindow(id, null, language, backend, center, seconds, windowInput);
    }

    synchronized boolean startDocumentWindow(String id, android.net.Uri document, String language, String backend, double center, int seconds) {
        return startSourceWindow(id, document, language, backend, center, seconds, null);
    }

    synchronized boolean startDocument(String id, android.net.Uri document, String language, String backend) {
        // The language participates in the checkpoint identity. Keep the
        // saved choice even when a newly linked EPUB now supplies a hint.
        if (validId(id) && checkpointFile(id).isFile()) {
            try (java.io.InputStream in = new java.io.FileInputStream(checkpointFile(id))) {
                byte[] header = new byte[64];
                int n = in.read(header);
                if (n > 0) {
                    String line = new String(header, 0, n, java.nio.charset.StandardCharsets.UTF_8).split("\n",2)[0];
                    if (line.matches("1:[0-9-]+:[a-z]{0,8}")) language = line.substring(line.lastIndexOf(':')+1);
                }
            } catch (IOException ignored) {return false;}
        }
        return startSourceWindow(id, document, language, backend, Double.NaN, 0, null);
    }

    private boolean startSourceWindow(String id, android.net.Uri document, String language, String backend,
            double center, int seconds, File cached) {
        if (job != null || !validId(id) || !language.matches("[a-z]{0,8}") || !(validWindow(center, seconds) || (document != null && Double.isNaN(center)))
                || !java.util.Set.of("cpu", "auto", "gpu").contains(backend)) return false;
        boolean hasGpu = !"cpu".equals(backend) && !gpuName().isEmpty();
        if ("gpu".equals(backend) && !hasGpu) return false;
        Job current = new Job(id, language, 0, threads(true), hasGpu, "auto".equals(backend));
        current.document = document;
        current.input = cached;
        current.keepInput = cached != null;
        current.center = center;
        current.windowSeconds = seconds;
        job = current;
        if (launch(current)) return true;
        job = null;
        return false;
    }

    private static boolean validWindow(double center, int seconds) {
        return Double.isFinite(center) && center >= 0 && seconds >= 24 && seconds <= 90;
    }

    private boolean start(String id, boolean sampled) {
        Job current = matching(id);
        if (current == null || current.output == null || current.written != current.size) return false;
        try {
            current.output.close();
            current.output = null;
        } catch (IOException error) {
            return false;
        }
        current.sampled = sampled;
        return launch(current);
    }

    private boolean launch(Job current) {
        current.running = true;
        current.status = "{\"state\":\"running\"}";
        try {
            context.startForegroundService(new Intent(context, TranscriptionService.class));
            return true;
        } catch (RuntimeException error) {
            current.running = false;
            return false;
        }
    }

    synchronized void runStaged() {
        Job current = job;
        if (current == null || !current.running || current.started) {
            if (current == null || !current.running) stopService();
            return;
        }
        current.started = true;
        worker.execute(() -> {
            String result;
            try {
                JSONObject transcript;
                try {
                    transcript = run(current, current.gpu);
                } catch (Exception | LinkageError gpuError) {
                    if (!current.gpu || !current.fallback || current.cancelled) throw gpuError;
                    transcript = run(current, false);
                }
                result = transcript.put("state", "done").toString();
                if (!current.cancelled) saveResult(current.id, result);
            } catch (Exception | LinkageError error) {
                result = "{\"state\":\"error\",\"message\":"
                    + JSONObject.quote(error.getMessage() == null ? "On-device Whisper failed." : error.getMessage()) + "}";
            } finally {
                current.cleanup();
            }
            synchronized (WhisperBridge.this) {
                current.running = false;
                // status() now returns the finished result. Drop the parsed
                // preview tree while the WebView imports and saves that result.
                current.preview.clear();
                if (current.cancelled && job == current) {
                    resultFile(current.id).delete();
                    current.status = "{\"state\":\"stopped\"}";
                }
                else current.status = result;
                stopService();
            }
        });
    }

    private JSONObject run(Job current, boolean gpu) throws Exception {
        awaitPower(current);
        current.backend = gpu ? "Vulkan GPU" : "Multicore CPU";
        WhisperEngine.Progress update = new WhisperEngine.Progress() {
            public void update(int percent) throws IOException {
                awaitPower(current);
                current.progress = percent;
            }
            public void decoded(long samples) { current.decodedSamples = samples; }
        };
        if (Double.isFinite(current.center)) {
            return WhisperEngine.transcribeWindow(context, current.input, current.document, current.language,
                gpu, gpu ? current.threads : Math.min(4, current.threads), update, current.center, current.windowSeconds);
        }
        if (current.sampled) {
            return WhisperEngine.sampleForAlignment(context, current.input, current.language, gpu, current.threads, update);
        }
        int[] seen = {0};
        // Full-book work can run for hours. Reserve capacity for the system,
        // the reader and playback. Short priority clips reuse this same worker.
        return WhisperEngine.transcribe(context, current.input, current.document, checkpointFile(current.id), current.language, gpu,
            Math.min(current.threads, threads(false)), update, segment -> {
                synchronized (WhisperBridge.this) {
                    if (seen[0]++ >= current.preview.size()) current.preview.add(segment);
                }
            }, (handle, checksOnly) -> current.priority != null && runPriority(current, handle, checksOnly));
    }

    private static final class PriorityClip {
        final String id;
        final double center;
        final byte[] pcm;
        boolean started;
        PriorityClip next;
        String result;
        final boolean checkWord, urgent;
        PriorityClip(String id, double center, byte[] pcm, boolean checkWord, boolean urgent) {
            this.id = id;
            this.center = center;
            this.pcm = pcm;
            this.checkWord = checkWord;
            this.urgent = urgent || checkWord;
        }
    }

    @JavascriptInterface public synchronized boolean requestPriorityClip(String book, String id, double center, String encoded) {
        return requestPriorityClip(book,id,center,encoded,false,false);
    }

    synchronized boolean requestPriorityClip(String book, String id, double center, String encoded, boolean checkWord, boolean urgent) {
        Job current = matching(book);
        if (current == null || !current.running || current.cancelled || current.sampled || Double.isFinite(current.center)
            || current.priority != null || !validId(id) || !Double.isFinite(center) || center < 0
            || encoded == null || encoded.length() > 1100000) return false;
        byte[] pcm = encoded.isEmpty() ? null : android.util.Base64.decode(encoded, android.util.Base64.DEFAULT);
        if (pcm != null && (pcm.length < 2 || pcm.length % 2 != 0 || pcm.length > 800000)) return false;
        current.priority = new PriorityClip(id, center, pcm, checkWord, urgent);
        notifyAll();
        return true;
    }

    // Only metadata is queued. One worker reuses the loaded model and
    // decodes each window after releasing the previous PCM buffer.
    synchronized boolean appendClip(String book, String after, String id, double center) {
        Job current = matching(book);
        if (current == null || current.cancelled || !current.running || !validId(id)
                || !Double.isFinite(center) || center < 0) return false;
        PriorityClip tail = current.priority;
        if (tail == null) return false;
        if (tail.next != null) tail = tail.next;
        if (tail.next != null || !tail.id.equals(after) || center <= tail.center) return false;
        tail.next = new PriorityClip(id, center, null, false, true);
        notifyAll();
        return true;
    }

    synchronized void dropClips(String book, String head) {
        Job current = matching(book);
        if (current != null && current.priority != null && current.priority.id.equals(head))
            current.priority = null;
    }

    synchronized boolean retarget(String book,String id,double center,boolean checkWord,boolean urgent) {
        Job current=matching(book);
        if(current==null || current.priority==null || current.priority.started ||
            !current.priority.id.equals(id) || !Double.isFinite(center) || center<0) return false;
        current.priority=new PriorityClip(id,center,null,checkWord,urgent);
        return true;
    }

    @JavascriptInterface public synchronized String priorityResult(String book, String id) {
        Job current = matching(book);
        if (current == null || current.priority == null || !current.priority.id.equals(id)) return "{}";
        if (current.priority.result != null) return current.priority.result;
        return current.running ? "" : "{}";
    }

    @JavascriptInterface public synchronized void releasePriorityClip(String book, String id) {
        Job current = matching(book);
        if (current != null && current.priority != null && current.priority.id.equals(id)) current.priority = current.priority.next;
    }

    private boolean runPriority(Job current, long handle, boolean checksOnly) {
        PriorityClip clip;
        synchronized (this) {
            clip = current.priority;
            while (clip != null && clip.result != null) clip = clip.next;
            if (clip == null || clip.started || current.cancelled || (checksOnly && !clip.urgent)) return false;
            clip.started = true;
        }
        // A user seek or imminent playback gap can take a bounded extra
        // slot between checkpoint batches. Reuse the same model and worker.
        int priority = android.os.Process.getThreadPriority(android.os.Process.myTid());
        String result;
        try {
            int budget = Math.min(threads(false), current.threads);
            if (clip.urgent) {
                int cores = Runtime.getRuntime().availableProcessors();
                // Let an urgent decode use a second core at lower priority
                // on small phones. The long transcript keeps its old cap.
                android.os.Process.setThreadPriority(cores <= 3 ? 5 : android.os.Process.THREAD_PRIORITY_DEFAULT);
                budget = Math.min(cores, cores >= 8 ? 3 : 2);
            }
            result = WhisperEngine.priorityClip(handle, context, current.input, current.document, current.language,
                budget, ignored -> {
                    awaitPower(current);
                }, clip.center, clip.pcm, clip.checkWord ? 16 : 24).toString();
        } catch (Exception failure) { result = "{}"; }
        finally {
            if (clip.urgent) android.os.Process.setThreadPriority(priority);
        }
        synchronized (this) {
            clip.result = result;
            // Dart polls every 540 ms. Give it a chance to merge a word
            // check and request the next passage before starting another
            // long sequential inference. wait releases the bridge lock.
            if (clip.urgent && current.priority == clip && clip.next == null) {
                long until = android.os.SystemClock.elapsedRealtime() + 1800;
                while (!current.cancelled && clip.next == null &&
                        (current.priority == clip || current.priority == null)) {
                    long left = until - android.os.SystemClock.elapsedRealtime();
                    if (left <= 0) break;
                    try { wait(left); }
                    catch (InterruptedException stopped) {
                        Thread.currentThread().interrupt();
                        break;
                    }
                }
            }
        }
        return true;
    }

    private synchronized String gpuName() {
        if (gpu == null) gpu = WhisperEngine.gpu();
        return gpu;
    }

    private void stopService() {
        context.stopService(new Intent(context, TranscriptionService.class));
    }

    @JavascriptInterface public synchronized boolean hasWork(String id) {
        Job current = matching(id);
        if (validId(id) && stoppedFile(id).isFile()) return true;
        return (current != null && current.output == null) || (validId(id) && resultFile(id).getBaseFile().isFile());
    }

    @JavascriptInterface public synchronized String status(String id, int offset) {
        Job current = matching(id);
        if (current == null) {
            if (validId(id)) {
                if (stoppedFile(id).isFile()) return "{\"state\":\"stopped\"}";
                try { return new String(resultFile(id).readFully(), StandardCharsets.UTF_8); }
                catch (IOException missing) { /* No finished result to restore. */ }
            }
            return "{\"state\":\"error\",\"message\":\"Whisper job was interrupted.\"}";
        }
        if (!current.running) return current.status;
        JSONArray batch = new JSONArray();
        int cursor = Math.max(0, Math.min(offset, current.preview.size()));
        int limit = Math.min(current.preview.size(), cursor + 128);
        for (; cursor < limit; cursor++) batch.put(current.preview.get(cursor));
        return "{\"state\":\"running\",\"progress\":" + current.progress + ",\"cursor\":" + cursor
            + ",\"through\":" + current.decodedSamples / 16000.0 + ",\"more\":" + (cursor < current.preview.size())
            + ",\"backend\":" + JSONObject.quote(current.backend) + ",\"preview\":" + batch + "}";
    }

    @JavascriptInterface public String hardware() {
        ActivityManager manager = context.getSystemService(ActivityManager.class);
        ActivityManager.MemoryInfo memory = new ActivityManager.MemoryInfo();
        manager.getMemoryInfo(memory);
        long free = new StatFs(context.getCacheDir().getPath()).getAvailableBytes();
        long gib = 1024L * 1024 * 1024;
        int recommended = free >= 6 * gib && memory.totalMem >= 6 * gib ? 2048
            : free >= 3 * gib && !manager.isLowRamDevice() ? 1024 : 512;
        return "{\"recommended\":" + recommended + ",\"autoThreads\":" + threads(false)
            + ",\"maxThreads\":" + threads(true) + ",\"cores\":" + Runtime.getRuntime().availableProcessors()
            + ",\"ramMiB\":" + memory.totalMem / (1024 * 1024) + ",\"freeMiB\":" + free / (1024 * 1024)
            + ",\"gpu\":" + JSONObject.quote(gpuName()) + "}";
    }

    private static int threads(boolean fast) {
        int cores = Runtime.getRuntime().availableProcessors();
        return Math.max(1, Math.min(fast ? 4 : 2, cores / (fast ? 2 : 3)));
    }

    @JavascriptInterface public synchronized void cancel(String id) {
        Job current = matching(id);
        if (current == null) return;
        current.cancelled = true;
    }

    // Called on the background method-channel executor. A resume queued
    // behind this call must never attach to a cancelled recognition job.
    synchronized void pauseAndDetach(String id) throws InterruptedException {
        Job current=matching(id);
        if(current==null || !current.running)return;
        current.cancelled=true;
        while(current.running)wait(250);
        if(job==current){
            current.cleanup();
            job=null;
        }
    }

    synchronized void cancelActive() {
        if (job != null) {
            job.cancelled = true;
            try {
                new File(context.getFilesDir(), "whisper-stopped-" + job.id).createNewFile();
            } catch (IOException ignored) {}
        }
    }

    @JavascriptInterface public synchronized void discard(String id) {
        Job current = matching(id);
        if (validId(id)) { resultFile(id).delete(); stoppedFile(id).delete(); }
        if (current == null) return;
        current.cancelled = true;
        if (!current.running) {
            current.cleanup();
            job = null;
        }
    }

    private static boolean validId(String id) {
        return id != null && id.matches("[a-f0-9-]{36}");
    }

    private File stoppedFile(String id) {
        return new File(context.getFilesDir(), "whisper-stopped-" + id);
    }

    private File checkpointFile(String id) {
        return new File(context.getFilesDir(), "whisper-checkpoint-" + id + ".jsonl");
    }

    synchronized boolean removeCheckpoint(String id) {
        return validId(id) && matching(id)==null && checkpointFile(id).delete();
    }

    @JavascriptInterface public synchronized void acknowledge(String id) {
        if (validId(id)) checkpointFile(id).delete();
        discard(id);
    }

    private AtomicFile resultFile(String id) {
        return new AtomicFile(new File(context.getFilesDir(), "whisper-result-" + id + ".json"));
    }

    private void saveResult(String id, String result) throws IOException {
        AtomicFile file = resultFile(id);
        FileOutputStream output = file.startWrite();
        try {
            output.write(result.getBytes(StandardCharsets.UTF_8));
            file.finishWrite(output);
        } catch (IOException error) {
            file.failWrite(output);
            throw error;
        }
    }

    private Job matching(String id) {
        return job != null && job.id.equals(id) ? job : null;
    }

    private static final class Job {
        volatile PriorityClip priority;
        final String id, language;
        final long size;
        BufferedOutputStream output;
        File input;
        android.net.Uri document;
        double center = Double.NaN;
        int windowSeconds;
        long written;
        boolean running, started, sampled;
        final int threads;
        final boolean gpu, fallback;
        volatile String backend = "Preparing";
        final List<JSONObject> preview = new ArrayList<>();
        volatile boolean cancelled;
        volatile boolean keepInput;
        volatile int progress;
        volatile long decodedSamples;
        volatile String status = "{\"state\":\"staging\"}";

        Job(String id, String language, long size, int threads, boolean gpu, boolean fallback) {
            this.threads = threads;
            this.gpu = gpu;
            this.fallback = fallback;
            this.size = size;
            this.id = id;
            this.language = language;
        }

        void cleanup() {
            if (output != null) {
                try { output.close(); } catch (IOException ignored) {}
                output = null;
            }
            if (input != null && !keepInput) input.delete();
        }
    }
}

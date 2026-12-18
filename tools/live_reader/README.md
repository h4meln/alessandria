# Android live reader test

The generated fixture uses 195% text and reviews the first matched word as soon as five matches are available. For a local EPUB and MP3, place them in the probe's external files directory as probe.epub and probe.mp3. If both fixtures are present, an empty file named use-epub selects the EPUB. The EPUB uses 155% text. Its run checks page attachment and seek response without assuming a reference transcription.

Use an isolated, disposable Android emulator. This runs the actual Flutter pages, Android MediaPlayer and on-device CPU Whisper job. The separate package uses fresh book IDs on every launch. Put all generated files and logs in the ignored `.reader-npm-cache/live` directory. Never add private media or model files to Git.

1. Generate a short offline WAV, text and word-onset CSV on Windows with `powershell.exe -NoProfile -File tools/live_reader/fixture.ps1`. The output is in `.reader-npm-cache/live/fixture/flutter_assets`. The directory name is for staging only. No test assets are bundled.
2. Run `flutter pub get` and `npm.cmd --prefix reader run build`. Use the usual Android release Gradle command with `-PliveReaderProbe` and `-Ptarget=<absolute path to tools/live_reader/probe.dart>`. Verify the APK package is `it.alessandria.reader.liveprobe` before installing it on the test emulator. Keep this APK separate from releases.
3. Push the three fixture files to `/sdcard/Android/data/it.alessandria.reader.liveprobe/files/` on the test emulator. For a full-book test use only a matching `probe.epub` and `probe.mp3` in that directory. The fixture provider is private to the test APK. The probe opens the original audio through a content URI.
4. Save `adb -s SERIAL logcat -T 1 -v raw flutter:I AndroidRuntime:E "*:S"` as `run.log`. Launch `adb -s SERIAL shell am start -n it.alessandria.reader.liveprobe/it.alessandria.reader.MainActivity`. Every four seconds capture one line in `run.mem` combining MemAvailable from /proc/meminfo and the TOTAL PSS line from `dumpsys meminfo it.alessandria.reader.liveprobe`.
5. To exercise memory pressure, compile low_ram.c for the emulator ABI with the Android NDK and run the binary from /data/local/tmp after the recognizer starts. This helper checks for an emulator, raises its own OOM score, holds at most 768 MiB for about 200 seconds and backs off as available RAM falls. Record actual MemAvailable and swap because Android can reclaim its pages. Send `am send-trim-memory it.alessandria.reader.liveprobe RUNNING_CRITICAL` while playing.
6. Run `node tools/live_reader/report.mjs run` with the prefix of the two log files. Stop the disposable emulator when done.

The probe sends touch events through Flutter's gesture system at the coordinates of a rendered word. The dispatch, Flutter post-frame callback and player acknowledgement are timed from the second pointer-up event. Acknowledgement measures MediaPlayer seek completion reaching Dart. An audible response requires a separate physical audio-output test. A rendered highlight on its expected page checks layout and routing. It cannot establish word accuracy. Compare to the independent reference timestamps for the generated fixture and check that actual recognition results have arrived before judging synchronization. The review event deliberately returns to an already recognized passage during ongoing transcription.

### Checking word timing during live transcription

To compare with separate audio measurements, run `node tools/live_reader/report.mjs --onsets private.csv run` after playback. Each line in this optional CSV contains a zero-based word ordinal in the current extracted edition and a start time in milliseconds, separated by a comma, without a header. Keep it with the ignored logs. Only use references from the same recording and extraction. A different edition can shift all the ordinals.

The report compares the assigned start of each observed word with the reference. Revisited words can appear more than once. The figures separate recognized or corrected words from estimates. A sparse model-generated reference is useful for detecting drift and cannot establish the exact time a listener hears a word.

### Tapping a word in an unindexed chapter

Create a private plain text file called `word-seeks` next to `probe.epub` and `probe.mp3` **after installing the probe**. Write one zero-based word ordinal per line. Supply only ordinals, never timestamps. The probe resolves the correct page and taps the word's painted bounds through Flutter. A single target allows 152 seconds after the tap for the slower standard path. With multiple targets the probe taps every 78 seconds and observes the last one for 72 seconds. Use separate fresh runs when testing a cold start. A preceding successful match changes the estimate for the next destination.

For a replay with a specific gesture cadence, supply an optional plain-text `tap-times` file alongside `word-seeks`. Use one increasing elapsed time in milliseconds per line, measured from the first Play request, with one value per ordinal. These values schedule touches only. The reader still estimates every media destination independently. Use `adb push` for both files so the probe can read them. Check the bootstrap record for the expected target count, compact mode and seed row count before scoring. A superseded search counts as an interrupted check, never a successful match.

With both `word-seeks` and `long-seeks` present, the probe follows the last tap with a scrub to 7,180 seconds after 74 seconds. It keeps listening without further gestures until 140 seconds after the last tap. Check the subsequent passage and page changes independently of the earlier word taps. With independent onsets covering that part of the recording, `scrubChecks` reports the first on-page highlight whose word starts within two seconds of the running player clock and the first such measured highlight. This loose tolerance is for finding the passage. Use the per-word timing errors to judge precision. Missing references can delay the first observed hit or leave it null.

Check the bootstrap record for `targets` and `compact`. Include the optional model file only for a compact run. Keep both audio reference timestamps and runtime logs outside Git. Score the trace with `node tools/live_reader/report.mjs --onsets private.csv run`. The `wordChecks` output distinguishes the initial time, a subsequent correction to the same word, and whether the reader displayed a measured highlight on the expected page. The signed error is in milliseconds relative to the reference time. A negative value means playback started early. The correction delay includes time since the first pointer event. An accurate seek acknowledgement alone says nothing about whether the destination time was right.

To verify the MP3 index separately, run the following from the project root.

```powershell
New-Item -ItemType Directory -Force .reader-npm-cache/live | Out-Null
javac -encoding UTF-8 -d .reader-npm-cache/live android/app/src/main/java/it/alessandria/reader/Mp3FrameIndex.java tools/live_reader/Mp3FrameIndexTest.java
java -cp .reader-npm-cache/live it.alessandria.reader.Mp3FrameIndexTest
```

### Compact acoustic alignment

For code-only tests from the project root, use a JDK 17 or newer. Create an ignored output directory first.

```powershell
New-Item -ItemType Directory -Force .reader-npm-cache/live | Out-Null
javac -encoding UTF-8 -d .reader-npm-cache/live android/app/src/acoustic/java/it/alessandria/reader/TextAlignment.java tools/live_reader/TextAlignmentTest.java
java -cp .reader-npm-cache/live it.alessandria.reader.TextAlignmentTest
```

For the Android experiment use the same release-mode probe twice with the same reader files. Build with the optional ONNX Runtime AAR described in [the Android inference notes](../../docs/tasks/01_native_whisper_spike.md). First run without a model in the external files directory. Then check the pinned SHA-256 from the notes and stage only that model as `cavaalign.onnx` next to the probe media. The probe copies it to private storage on launch. This sideload is specific to the disposable test application. The normal application has a separate, verified opt-in download. Each launch creates new book and audio IDs. The probe never imports recognition results from the preceding job.

For a separate long-book test, create an empty file called `long-seeks` next to the media before launching. The probe seeks to 3,580 s and 7,180 s and attempts a double tap in each passage. Use a recording long enough for both seeks. The probe logs when a window requested a passage search, its processing time and the number of proposed matches. A nonempty proposal does not imply the timing was accepted or ready for playback. Check the subsequent highlight records.

For a saved-timing regression, optionally supply `shifted-transcript.json` in the same disposable directory. This is a JSON array of transcript segments with `start`, `end` and `words` arrays. Each word has `text`, `start` and `end`. Times are in seconds. Use only a synthetic clock here. Keep reference onsets off the device.

In the 0.6.10 stress case, two empty starter rows precede three blocks of 24 segments of 20 consecutive words each. Each block starts 240 ordinals before its target. Assign 0.4 seconds per word, with the three target words at 3,540, 5,665 and 7,140 seconds in chronological order. Write the two tap ordinals, 14256 then 8753, one per line to `word-seeks`. With `long-seeks` also present, the probe follows these taps with a player seek to 7,180 seconds, leaving normal follow enabled. Check the active transcript and playback state in the status records.

For a buffered tap the first seek acknowledgment only reports preparation. Look for `correction` followed by `correctionAck` for the new serial. The report separates initial dispatch and Android acknowledgment from `timeToPlaybackMs`. Compare the corrected clock with a separately measured reference. The probe does not measure speaker output.

Use `node tools/live_reader/report.mjs --onsets private.csv before after` to compare first visits to word ordinals shared by two complete runs. Weighting each common word once limits the effect of different adaptive tap destinations. A run can still skip hard words. Inspect total observations, the count of words with a reference, off-page samples, seek callbacks and memory alongside the paired numbers. Check the pressure helper log for early termination.

The 0.6.11 probe also records the Android pause and resume acknowledgments. Check the `holds` array for each pause, its duration, the difference between the stopped and restarted media positions, highlight changes during the pause and any superseding gesture. An interrupted pause is a canceled request. For a live slider test, require a paused acknowledgment at the requested destination, an automatic restart there and a measured word with independent reference coverage. Check `followingPages` and `largestWordStep` on each tap to catch late drift after an initially correct start.

For the sustained-pressure subset, use `node tools/live_reader/report.mjs --onsets private.csv --paired-after-ms 35000 before after`. This scores the first observed visit to each shared word after the first 35 seconds of playback in both traces. RAM and tap metrics still describe each whole run. Percentiles use the observation at zero-based index `floor((n - 1) * p)`.

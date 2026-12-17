# Alessandria

Alessandria combines a local bookshelf, a manga and ebook reader, and an audiobook player with synchronized text. The Android interface uses Flutter and Material 3 in `lib/`. The Android platform view and desktop browser share the document renderer, book database, and playback engine in `reader/`. Android retains Java and JNI for folder access, background audio and transcription. The original Wails and Go audiobook player remains in the repository.

## Android

Use a recent Android System WebView on a 64-bit Android 10 or later device. The APK includes ARM64 and x86-64 libraries for the bundled multilingual tiny Whisper model.

Get the Android APK from [GitHub Releases](https://github.com/h4meln/alessandria/releases/latest). Install it over the existing app to keep your library. In **Settings → App updates**, **Check automatically** is on by default and checks GitHub once a day while the app is open. Turn it off to use **Check now** only. The check requests public release information without sending book or playback data. **Download APK** opens the matching release asset in Android. Installation is always manual.

For a Windows build, install Flutter 3.50.3 with Dart 3.14, Android SDK Platform 36, Build Tools 36.1.0, NDK 28.2.13676358 and CMake 3.22.1. Set `ANDROID_HOME`, `FLUTTER_ROOT` and `JAVA_HOME` (JDK 17 or later). The included wrapper uses Gradle 9.5. With Node.js 20 or later and npm installed, run from the project root.

```powershell
npm --prefix reader ci
./android/build-debug.ps1
```

The first build downloads and checks the pinned whisper.cpp source and model. The script writes `build/Alessandria-debug.apk`. To build from Android Studio, first run `flutter pub get`, `./android/prepare-whisper.ps1` and `npm.cmd --prefix reader run build`, then open `android/`. The project uses the existing development signing identity for sideloaded upgrades. Use your own signing configuration for a separate distribution.

Run `flutter test`, `dart analyze lib test` and `node --test reader/tests/*.test.mjs` for component and engine tests. After building reader assets, run `node reader/tests/material-epub.mjs` and `node reader/tests/linked-playback.mjs` with Playwright and Chromium installed. Both use generated books.

If the SDK has Linux NDK and CMake binaries accessible through WSL, run `./android/prepare-whisper.ps1`, then `wsl -- bash ./android/build-whisper-wsl.sh /mnt/c/path/to/Android/Sdk`. Build with `./android/build-debug.ps1 -PrebuiltWhisper` so Windows Gradle packages the native libraries built in WSL. The WSL build enables Vulkan for ARM64 by default. Set `ALESSANDRIA_VULKAN=0` in WSL for a CPU-only build.

## Desktop browser

```sh
npm --prefix reader ci
npm --prefix reader run dev
```

Open the URL printed by Vite. Manage library offers folder import on Android and desktop. Android remembers the selected folder and its displayed path. Browser folder paths are relative to the selected folder. Keep the same origin across sessions to access the same library.

## Library and reader

- Import DRM-free EPUB, PDF, TXT, Markdown, FB2 and HTML. EPUB and HTML use extracted text and EPUB can include local raster images. PDFs retain their page appearance.
- Import CBZ, CBR, ZIP, RAR, and JPEG, PNG, WebP, GIF, AVIF or BMP images. Comic archives are identified by their contents, including RAR4 and RAR5 files named `.cbz`. Android folder import indexes individual comic volumes, EPUB, PDF, text and audiobook files, and folders of loose comic pages in place. Keep the originals in the selected folder, or enable **Copy folder books into library** and rescan for local copies. Unpack large ZIP collections before importing individual volumes.
- Import MP3, M4A, M4B, AAC, Ogg, Opus, WAV and FLAC. Playback depends on the device codec. Each audiobook has a library cover, a player, and a transcript view.
- The 3D shelf uses one centered plank per populated row. Spine thickness grows with the page count. Use Book details to override the count, or Manage library to disable scaling. Mouse and pen hover tilt books out of the shelf to reveal their covers. On touchscreens, hold and drag across spines to preview, or tap a book to open its details. [Virtual Bookshelf](https://github.com/petargyurov/virtual-bookshelf)
- The shelf shows the current folder and its title count. Swipe across the shelf or use the arrows beside the count to change folders. Tag filters show matching titles across folders. Open Settings with the three dots to choose formats, archive depth, theme and transcription. Open Manage library from the floating book button to import files or folders and set books per shelf. Android runs folder scans with a foreground service. If Android ends the process, reopen the app to resume the scan. Tap a saved folder tile to scan it again.
- Swipe up from the reader’s bottom handle to show navigation and editing tools. Tap the small pencil to switch to the large pen, pencil, highlighter, eraser and color controls. Settings can restrict drawing to stylus input. Use **Edit text** on text pages or **Edit** next to an audiobook passage. Text corrections and ink are saved as local overlays. PDF and image pages support ink. An edited transcript passage keeps its segment timing.
- The library, files, edits and progress are stored on the device or browser. DRM, AZW/KFX, MOBI, CB7/7z, encrypted or split RAR archives, PDF content editing and annotation export are outside this build.

## Reading and background work

The bottom dock shows the current audiobook and its play, pause and stop controls while you browse or read another title. When playback is idle, the dock can reopen your last book at its saved page. Android playback also exposes a media session with system play, pause, seek and skip controls. Tap **Activity** to monitor, stop, or remove entries. A stopped folder import keeps books already added, and stopping local Whisper keeps completed checkpoints. Enable Android job notifications from Activity to access the background services' Stop actions. The bundled transcription server checks for client disconnects and releases its model between decoded segments.

In a linked ebook, tap a word once to show or hide the reading controls. Double-tap the same word to play from there. Play resumes from the paused position even while word timings are still being prepared. Words with estimated timings keep a separate highlight.

## Whisper transcription

The linked reader shows elapsed time while waiting for the first chunk, then the percentage of the audiobook processed. Copying audio is a separate preparation step. The small pause button beside the percentage controls transcription independently of audiobook playback. Continuous linked transcription uses up to two CPU threads to leave room for Android and the reader.

Choose **Settings → Transcription → Engine**.

- **On device** uses the multilingual quantized tiny model bundled in the Android APK. On a fresh Android install it is enabled for new audiobooks. No server, network connection, or model download is needed at runtime. Audio is decoded through Android and passed to Whisper in bounded windows, with approximate word timing. Long audiobooks can take substantial time and battery. Completed chunks appear as preview text during inference. Once the audio is staged, Android runs inference in a foreground service that can outlive the reader screen. Finished results remain on disk until the reader saves them. Each completed inference chunk is committed to disk. After Android stops an in-flight job, reopening restages the audio and resumes inference at the saved sample offset. The unfinished chunk is processed again. Existing server settings are preserved when upgrading.
- **Server** uploads the audio to the HTTPS endpoint you configure. The desktop browser uses this engine. You can select **Transcribe** in any audiobook for either engine, or import existing timestamp JSON in the original MVP format. Use **Maximum audio size (MiB)** in Settings to change the app limit for either engine. Choose 512, 1024 or 2048 MiB. Android suggests a preset using available storage and memory. Android offers Auto, GPU and Multicore CPU. On ARM64 builds with Vulkan enabled, Auto tries a supported Vulkan GPU and falls back to CPU if it is unavailable or returns an error. Vulkan mode already uses CPU decoding, preprocessing and the GGML CPU backend alongside GPU work. Mali and Adreno share the Vulkan API, with device-specific capabilities and drivers. The x86-64 emulator library uses CPU. Settings show detected cores, RAM, free storage and GPU. On-device transcription needs room for a temporary audio copy.

The included optional server uses faster-whisper. Start it on a computer or server with:

```sh
cd transcription
python -m venv .venv
# Activate .venv using your shell's activation command.
python -m pip install -r requirements.txt
python -m uvicorn server:app --host 127.0.0.1 --port 8000
```

For local browser testing, enter `http://127.0.0.1:8000/transcribe` in Settings. For Android, host the service behind a reachable HTTPS proxy with a trusted certificate, set `ALESSANDRIA_TOKEN` on the server, and enter the same access token in Settings. The service accepts a multipart POST with `file` and optional `language` fields and returns timestamped segments and words. Configure the proxy to allow the expected upload sizes and transcription duration. The bundled service defaults to 512 MiB per file. Set its `ALESSANDRIA_MAX_AUDIO_MIB` environment variable and restart it to raise its separate limit.

The first transcription downloads the model. Environment variables `ALESSANDRIA_MODEL`, `ALESSANDRIA_DEVICE`, and `ALESSANDRIA_COMPUTE` default to `base`, `cpu`, and `int8`. `ALESSANDRIA_ORIGINS` can override the comma-separated CORS origins if you host the browser reader elsewhere.

Enable **Transcribe new audiobooks automatically** or open an audiobook and press **Transcribe**. The [alignment example](examples/alignment.json) shows the original manual timing format.

## Original desktop player

The legacy Wails player is for Linux. It uses Go, Node.js, GTK3 and WebKit2GTK. Install Wails v2.9.1 and use `wails dev -tags webkit2_41` or `wails build -tags webkit2_41` with WebKit2GTK 4.1. It can play an MP3 with an existing timing JSON and navigate between words, phrases and paragraphs.

### Experimental CTC timing import

For a short passage, use a local 16 kHz mono WAV excerpt and the exact passage
from the linked ebook. Keep the clip start on the audiobook playback clock.
The optional tool requires NumPy and ONNX Runtime. It accepts the Italian
[parseh/aligner-it](https://huggingface.co/parseh/aligner-it) ONNX model and its
matching vocabulary.

```powershell
python transcription/ctc_align.py model.int8.onnx vocab.json clip.wav passage.txt timing.json --origin 129.03
```

Open the audiobook's **Audiobook link and timing** panel and select **Import
timing JSON**. The CTC word timings are added to the linked ebook without
replacing the existing full transcript. The reference excerpt must occur once
in the ebook. The Android APK imports the timings, while CTC inference runs on
the computer that executes the script.

To check upcoming grey passages automatically on a USB-connected Android
tablet, run the companion on the computer with the same model and vocabulary.

```powershell
python transcription/ctc_service.py model.int8.onnx vocab.json
adb reverse tcp:8765 tcp:8765
```

Open the linked ebook and turn on **Auto CTC** and **Auto-sync narration** in
the reader tools. The companion listens only on loopback. Auto CTC accepts
only short folder-based audiobook clips and falls back to on-device Whisper
when the companion is unavailable or rejects a passage. Keep the USB
connection and companion running to use this mode.

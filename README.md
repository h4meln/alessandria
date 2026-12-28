# Alessandria

Alessandria combines a local bookshelf, an ebook and comic reader, and a synchronized audiobook player. Android uses Flutter Material 3. Dart owns the library, document parsing, pages, ink, selection, timing index and reader controls in `lib/`. Android provides the media clock, notifications, document access and JNI speech recognition. PDF pages use PDFium. The desktop browser application is in `reader/`. The original Wails and Go player is also included.

## Android

Use 64-bit ARM or x86 Android 10 or later. Get the APK from [GitHub Releases](https://github.com/h4meln/alessandria/releases). Install over your current copy to preserve your library. Uninstalling deletes local data.

**Word timing** — Try optional on-device [forced alignment](docs/READER.md#optional-forced-alignment) from **Settings → Data and storage → Word synchronization**. The download is 16 MB. Leave it disabled to keep the previous memory profile and timing method.

See the [Material 3 Expressive component inventory](docs/MATERIAL_AUDIT.md) for the controls, themes and reader-specific drawing used on Android.

**First upgrade from 0.5.0 or earlier** — Keep the app open during the one-time transfer. A separate, temporary Android process uses System WebView to read the old local IndexedDB origin. It copies imported files, annotations, edits, positions and folder references to app storage and exits. Leave enough free storage for another copy of files imported into the old app. Books linked to folders keep their existing permissions. The old database remains intact. Fresh installs and subsequent launches use Flutter directly.

**Updates** — Open **Settings → Updates** for automatic checks, prereleases and manual installation. Alessandria checks GitHub when the library is idle on launch and when you return at least an hour after the last check. You choose when to download. Android may require permission and installation confirmation. Files are staged in private cache and verified against the release SHA‑256, installed package, version and signing certificate. Books and speech stay local. See the [reader guide](docs/READER.md).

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
- Import CBZ, CBR, ZIP, RAR, and JPEG, PNG, WebP, GIF, AVIF or BMP images. Comic archives are identified by their contents. Keep files in their selected folders, or enable **Keep local copies of new folder books** before importing. Very large or encrypted archives may require unpacking first.
- Import MP3, M4A, M4B, AAC, Ogg, Opus, WAV and FLAC. Playback depends on the device codec.
- Use the shelf and folder controls to browse titles. Book details include metadata, tags, favorites, cover replacement and audiobook linking. Use **Settings** for import formats and archive depth. Tap a saved folder to refresh it.
- Tap once to toggle navigation and reading tools. Use the pencil for ink, marker and eraser controls. A stylus-only setting is available. Use **Edit page text** for local corrections or long-press an audiobook passage to edit its transcript.
- PDF content editing, DRM-protected books, split archives and annotation export are outside this build.

## Reading and background work

The library dock controls the current audiobook. Android exposes a media session for play, pause, seek and skip controls. Activity lists import and transcription jobs. Stopping an import keeps books already added. Pausing transcription retains completed checkpoints.

In a linked ebook, tap a word once to show or hide the reading controls. Double-tap the same word to play from there. Play resumes from the paused position even while word timings are still being prepared. Words with estimated timings keep a separate highlight.

## Whisper transcription

Android uses the bundled multilingual quantized tiny Whisper model on the CPU. The same worker handles priority windows for the linked page and upcoming pages. The elapsed time or decoded fraction appears beside the audio controls. Pause transcription independently of playback. Unconfirmed times have a lighter highlight and dotted underline. A seek never waits for a new recognition pass.

Link an ebook or choose **Transcribe on device** in audiobook tools. The reader also accepts [timing JSON](examples/alignment.json) including MVP phrases and verified CTC excerpts.

### Desktop browser transcription

The included optional server uses faster-whisper. Start it on a computer or server with:

```sh
cd transcription
python -m venv .venv
# Activate .venv using your shell's activation command.
python -m pip install -r requirements.txt
python -m uvicorn server:app --host 127.0.0.1 --port 8000
```

For local browser testing, enter `http://127.0.0.1:8000/transcribe` in Settings. The service accepts a multipart POST with `file` and optional `language` fields and returns timestamped segments and words. Configure your proxy to allow the expected upload sizes and transcription duration. The bundled service defaults to 512 MiB per file. Set its `ALESSANDRIA_MAX_AUDIO_MIB` environment variable and restart it to change the limit.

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

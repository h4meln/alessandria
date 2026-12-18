# Alessandria on Android

## Add a book or audiobook

Choose **Add books**. A connected folder lets Alessandria open books in place. Keep the originals in that folder and keep its Android permission. **Settings → Data and storage** controls whether new folder imports are copied. For files picked individually, enable **Link individual files** to keep their originals in place too. Archives and image sets can require local copies.

Open a title to read. Tap the left or right edge, or swipe, to turn a page. Manga can reverse the direction. Tap the middle for controls. Use the text icon for size, line spacing and margins. **Auto** uses the reading font in **Settings → Customize**. Tap a footnote reference to open the note. For annotations, each drawing tool remembers its own size.

The page selector shows the current page and total when layout is complete. You can enter a page while the reader is still counting. The reader opens it once it has the complete page list. The active drawing tool rises above the case and keeps its own width setting.

The page appearance sliders preview both side and vertical margins. On very narrow screens and two-page spreads the reader limits the padding to keep the text visible. EPUBs can set their own paragraph indents, centered headings, inset verse, and right-aligned credits within those margins.

For older EPUBs the reader looks for the same text around each saved position before changing layout. An ambiguous annotation or an edited section that changed can keep the earlier layout active. Keep the existing library and its annotations.

## Listen and read

Tap the scalloped **Play** button to resume from the library, mini-player or reader. Playback starts as soon as the player is ready. The brief animation shows that the tap registered. You can tap again to pause while it animates. Android's reduced-motion setting skips the animation.

In book details choose **Link an audiobook**, or choose **Link an ebook** from the recording. Both views show the same connection. Double-tap a word to seek and play. The solid highlight uses recognized, imported or corrected timing. A lighter highlight with a dotted underline is an estimate. Different editions and omitted passages can cause drift. Manually turning a page suspends following. Double-tap a word to start following again.

**Automatic transcription** controls whether linked work starts or resumes automatically. Use the player or activity list to pause work already running. A long recording can stay below 0.1% for some time. The elapsed time shows while the recognizer starts. Recognition runs on the device and can be slower than playback.

With automatic transcription on, the reader requests short clips ahead of playback and adjusts the distance to the processing speed. If the optional Italian acoustic pack was installed earlier, the reader can also compare the printed phrase with independently heard words when there is enough free memory. This pack is separate from the APK. Playback does not wait for these checks.

### What happens when you double-tap

The selected word lights up immediately. Keep automatic transcription enabled for audio checks. With **Forced alignment** enabled, a manual correction or a word already confirmed in a located passage plays directly. For an uncertain word, the player prepares the estimated position and waits there silently. A stored transcript can be wrong even when it contains the exact words.

The reader checks up to five short clips. The counter shows the current attempt. It can move forward or backward through the recording to find your phrase. When the evidence matches, playback starts at the corrected word. A short gap between measured words can still have an estimated time, shown with a dotted underline. **Play now** skips the wait and plays the current estimate with word following off. **Cancel** ends the check. A new tap or manual navigation also cancels it.

If the check fails, playback stays paused and a message explains what happened. Repeated or omitted passages can prevent a match. When the device is short of memory, the reader can wait for resources and retry. A new search can take several seconds or longer.

With forced alignment off, ongoing transcription can check uncertain words using the standard recognizer. Matching can take longer. If transcription is disabled, the reader can use existing word times.

### When speech and text lose sync

During linked reading with automatic matching, the player pauses and the reader clears the moving highlight when there is no supported phrase at the playback position. The page stays in place. The reader checks the stopped position in the recording. Only a match at that position can restart both playback and highlighting. **Cancel** leaves the player paused. **Listen only** continues the audio with word following off. Double-tap a word to start following again.

When a few words are missing inside an otherwise matched phrase, the reader can bridge the gap using the verified words on both sides. A dotted underline marks those estimates. A long gap, a one-sided estimate, or a stale transcript alone in forced alignment mode cannot carry the highlight onto an unrelated page. If the reader cannot find the passage, playback stays paused. This can happen in opening credits, songs, or material missing from one edition.

### Optional forced alignment

Open **Settings → Data and storage → Word synchronization → Download and enable** to try [CavaAlign v1](https://huggingface.co/cava-reader/cavaalign-v1). Alessandria downloads 16 MB of model weights from Hugging Face and checks their SHA-256 digest. The APK does not contain the weights. The model runs on your device. It receives short sections of the audio and text while automatic transcription is enabled, the reader is open, and playback is following the text. Books and recordings stay local.

The model needs additional RAM and CPU time. The app skips new requests if the device reports low memory or overheating. When the wording differs, a passage repeats, or speech runs ahead of recognition, the reader can still show estimates. A dotted underline marks those words. Manual corrections take priority.

Turn off **Forced alignment** to use the previous synchronization method. **Remove alignment model** also frees the space occupied by the model. The latest 32 matched windows per recording can be reused after re-enabling. They are separate from transcription checkpoints, manual corrections and reading positions.

The reader uses pauses in the audio to correct provisional pacing. A newly decoded phrase can move the highlight back into sync. Saved acoustic timings can follow layout changes if several distinctive words identify the same passage. Ambiguous phrases stay unconfirmed. Manually entered word times take priority.

## Free up storage

**Settings → Data and storage → Storage on this device** shows app files separately from the APK. Linked originals live outside this total. Imported audio often accounts for the largest part of app data.

* **Imports** shows copies and linked titles. For a single local copy, pick its identical original file and confirm the change. The original must remain accessible. Alessandria keeps the existing title, annotations and resume position.
* **Clear temporary files** clears unused working copies of linked books. It leaves recordings, annotations, completed transcripts and the previous library intact.
* **Checkpoints** lists partial recognition work. Pause a running job before removing its checkpoint. Removing one discards partial progress for that title. The next transcription starts from the beginning.

Avoid clearing Android app data or uninstalling to free space. Either action can erase private books and annotations.

## Appearance and updates

Open **Settings → Customize → Themes** to choose system, light, dark or OLED, a palette and contrast. On supported Android phones, **Settings → Customize → System colors** follows the phone's palette independently of brightness. Turn the switch off to return to the last manual palette. Changing **Reading font** sets the app typeface and the reading default. You can still choose a different font in an individual book. The palette with the eyedropper accepts a six-digit RGB color. The language selector sets the app locale. Some reader commands and messages are still in English.

Install the complete APK over your existing version. Keep the current app installed if Android rejects the package. Clearing app data or uninstalling can remove your private files.

**Settings → Updates** checks GitHub when the library is idle. Automatic checks run on launch or resume. Disable prereleases to follow stable releases. Use **Check now** to request an upgrade and confirm the installation when prompted. Android may require permission to install from Alessandria.

From 0.6.5 the update screen shows the version, percentage and transferred size. **Pause update** keeps the partial APK in private cache. **Resume update** checks GitHub again and requests the remaining bytes for the same file. A new release, a cleared cache or a server that ignores a range request can restart the transfer. Before installation, Alessandria verifies the size, SHA-256 digest, app ID, version and signing certificate. A rejected installer session can report an Android error code in the Updates screen.

Older versions show **Checking GitHub…** throughout the download and discard a partial download when you leave the app. For the first upgrade, keep the app open or download the APK directly from the [release page](https://github.com/h4meln/alessandria/releases). Wait for the download to finish before opening it.

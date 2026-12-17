# Android reader architecture

## Which source runs

The 0.6 Android build starts Flutter in MainActivity. The browser build under reader/src remains the reference for older behavior, including the illustrated tools in instruments.js, the shelf treatments in material.css and the matching passes in audiobook-alignment.js. Build its assets with `npm.cmd --prefix reader run build` before Android packaging. LegacyExportActivity is the only migration WebView. It runs in a separate process with network loading blocked. It reads the old IndexedDB origin, copies imported data once and leaves the old library and persisted permissions intact.

## Reading and layout

* Store in lib/catalog.dart serializes the index and book records separately. Positions and marks use the source section plus a UTF-16 offset. Page numbers depend on typography and viewport size.
* lib/documents.dart walks EPUB spine items with XML and HTML parsers. It resolves local resources, line breaks, styled verse, headings and note targets. Reflowable illustrations occupy a placeholder character. They are decoded only for the visible leaf. This renderer implements a subset of publisher CSS, not a browser layout engine.
* lib/book_view.dart paginates with TextPainter using the same spans and placeholder sizes as the page painter. A new measurement pass resolves the reading section and neighbors first. Remaining fragments are measured between frames. Old layout records are transferred only when affected fragments can be identified without guessing. Otherwise the earlier layout is retained.
* A tap in the outer fifth turns the page. A center tap toggles controls. Links take precedence. Flutter's double-tap gesture sends the word seek independently of the recognition queue. A zoomed image keeps pan gestures. Pens store separate width and color preferences.

## Audio clock and matching

ReaderSession prepares one Android MediaPlayer and owns the clock, serializes seeks, ignores old callbacks and saves resume positions. PlaybackService updates the system media session. Flutter interpolates the most recent player sample for at most 320 ms and advances a repaint notifier. The entire library need not rebuild for every word.

The original JS reader matched narration runs, applied user repairs and interpolated unsupported words. lib/narration.dart ports these responsibilities to a background isolate. It stores compact numeric offsets, ranks and timestamps. It carries six words across segment boundaries, scores nearby phrases, rejects weak relocations and preserves stronger corrections. Local pause analysis can identify the start of speech after illustrated front matter and refine provisional sentence or stanza timing. Its results stay estimated. Recognition, imported timings and explicit user corrections take precedence. The estimates cannot establish word accuracy for abridgements, unrecognized passages or a different edition.

lib/speech.dart polls a bounded preview cursor. WhisperBridge and WhisperEngine use one JNI model for sequential work and nearby priority clips. A queued clip can follow a seek until decoding starts. Existing checkpoints retain their original language identity. New work can use the linked EPUB language. The optional acoustic bridge and older desktop services are separate from the bundled CPU transcription path.

## Storage and updates

Linked books retain their Android document URIs. The reader can materialize a temporary random-access copy for a book. Audio streams directly through the document provider. Converting an existing private copy to a link requires a persisted grant, byte comparison, explicit confirmation and a saved replacement URI before removing the redundant file. Annotation records never enter the cache cleaner. Checkpoint removal targets only a named inactive recognition checkpoint.

The GitHub updater runs on a separate executor. It uses HTTPS, verifies the release digest and package identity, and streams a signed upgrade into an Android PackageInstaller session. It defers installation while reading or importing. Android controls whether a user prompt is required. The local reader guide explains available controls.

## Verification

Run `flutter test`, `dart analyze lib test` and the browser tests. For listening under pressure use [the isolated live probe](../tools/live_reader/README.md) with a fresh book ID. Record the device, fixture, backend, PSS and swap, measured versus estimated coverage, off-page samples, dispatch delay and player acknowledgement separately. Keep media, model files and raw logs local.

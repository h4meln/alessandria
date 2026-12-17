# Direct dependency inventory
The current Android reader resolves Flutter and Dart packages in pubspec.lock. Material UI and Flutter localizations supply controls and locale resources. The document layer uses archive, html, xml, koni_archive_core, koni_rar and pdfrx_engine with PDFium. Android also supplies its own MediaPlayer and the existing JNI recognition libraries. See Settings → About → Open-source licenses in the installed app.

## Browser and legacy dependencies
Versions and license identifiers for the web reader come from reader/package-lock.json. Before distributing an APK, verify the packaged notices for the resolved build and its transitive components.

| Component | Use and target | License evidence and release action |
|---|---|---|
| Material Web 2.5.0, pdfjs-dist 4.10.38 | Browser controls and PDF rendering | Apache-2.0 in lockfile. Review licenses and applicable NOTICE files. |
| zip.js 2.25.0 | ZIP and EPUB | BSD-3-Clause in lockfile. Retain notice. |
| node-unrar-js 2.0.2 | RAR worker | Wrapper MIT. Review separate decoder terms in reader/public/licenses/unrar.txt. |
| Vite 5.4.21 | Web build | MIT in lockfile. Build tool only. |
| whisper.cpp 1.8.3 | Android JNI | prepare-whisper.ps1 pins source hash and copies upstream license. Check binary notice bundle. |
| Tiny Q5_1 weights and benchmark base Q5_1 | Local ASR | Verify model provenance and redistribution notices independently of code license. Base belongs to spike only. |
| Vulkan headers 1.4.335 | Native acceleration | prepare-whisper.ps1 copies upstream license set. Verify backend on each GPU. |
| Wails v2.17.1, beep v1.4.1 | Go desktop player | go.mod pins versions. Desktop binary license aggregation unverified. |
| faster-whisper, FastAPI, uvicorn, python-multipart; ONNX Runtime and NumPy | Optional Python services | requirements.txt uses ranges and ctc_service.py imports ONNX Runtime and NumPy. Environment is not fully pinned. Keep outside embedded inference acceptance. |

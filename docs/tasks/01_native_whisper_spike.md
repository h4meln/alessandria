# Native feasibility

**Dependencies.** Baseline audit.

**Scope and preservation.** Use isolated app_process worker and existing JNI library, with local base Q5_1, four threads and a 16 kHz WAV. Keep production model unchanged.

**Validation.** Run tools/whisper-spike/WhisperEngine.java on Android through D8 and app_process. Compare CPU and Vulkan.

**Completion gate.** GO requires intelligible output, stable disposal, acceptable memory and RTF below one on reference device. CONDITIONAL GO if one backend qualifies. NO-GO for invalid output, crashes or infeasible resource use.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

## Reference-device result

Xiaomi 24091RPADG, Android 16, arm64. The isolated Java worker loaded the production JNI library and base Q5_1 (SHA-256 422f1ae452ade6f30a004d7e5c6a43195e4433bc370bf23fac9cc591f01a8898). The upstream 11-second jfk.wav fixture was decoded to mono 16 kHz signed PCM before transfer. Four CPU threads produced intelligible English and word timestamps, loaded in 0.481 s and inferred in 22.647 s. RTF was 2.059 and process VmHWM was 310076 KiB. The worker released the native context before exiting.

Adreno 735 Vulkan initialized and allocated model and compute buffers. Android killed the isolated process before a transcript or peak-memory measurement was returned. The kill cause is unverified. Verdict is NO-GO for promoting this configuration to continuous production inference on this tablet. Keep the shipped tiny model. A smaller model or sparse look-ahead still needs a sustained accuracy and speed benchmark. The isolated JNI entry point is tools/whisper-spike/WhisperEngine.java; it operates on a local model and fixture without a server.

## Compact forced alignment

The same optional ONNX Runtime build flag below also enables the compact aligner in 0.6.8. The app can download [Cava Reader's CavaAlign v1](https://huggingface.co/cava-reader/cavaalign-v1/tree/8f8b0fafe5800d4d259feaf4af16eb7efd2a3d66) separately, with explicit opt-in. The model is published under [AGPL-3.0](https://huggingface.co/cava-reader/cavaalign-v1/blob/8f8b0fafe5800d4d259feaf4af16eb7efd2a3d66/LICENSE). The APK contains the runtime and Alessandria's own alignment algorithm. The download is pinned to 16,020,441 bytes with SHA-256 `79b0aeafd305ba663a399251e61b3f98be608f16edefa40b73b6e67eddc548be`. No model weights or third-party alignment code are in this repository.

## Optional Italian acoustic alignment test build

The Android variant adds the local acoustic backend when Gradle receives `-PitalianAcousticRuntime=<absolute path to onnxruntime-android-1.32.0.aar>`. The tested Maven artifact is com.microsoft.onnxruntime:onnxruntime-android:1.32.0, SHA-256 8e8dbb412ed4939675a157702f0c1e3621b436a645af7f7244536ac20bfad628.

The test tablet has the Italian wav2vec2 quantized model in private app storage as `files/italian-ctc-94009e74.onnx`. Its SHA-256 was verified before copying: 94009e742d5fa40976eb5594e038199e3a3ca81eee21de28c9b86493e7325da5. The APK contains the runtime; the 356296099-byte model is provisioned separately. An APK-only install on a fresh device does not enable this backend. The existing Whisper path remains available in builds without the optional runtime or weights.

On the reference tablet the 1.32.0 isolated worker exited normally after producing 814 frames from the 16.3-second DUNE fixture. Loading took 1.29 s and inference took 5.95 s with three intra-op threads. Aligning these emissions through the reference implementation reproduced all 32 shared recorded cue start times in timing-v2.json. This checks implementation agreement, not independent human timing accuracy.

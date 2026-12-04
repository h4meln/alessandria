# Runtime boundaries
The mobile application starts in Android MainActivity. It exposes Java bridges to the bundled Vite application. FolderImport resolves persisted document-tree references. Reader metadata lives in IndexedDB through reader/src/storage.js. main.js owns active book and playback state. There is no Flutter runtime, Dart isolate or dependency-injection container in this application.

WhisperBridge schedules work. WhisperEngine decodes MediaCodec output to 16 kHz mono and invokes JNI in android/app/src/main/cpp/whisper_bridge.cpp. WhisperCheckpoint retains partial transcription. The alignment engine indexes normalized text, matches transcript phrases and estimates gaps between ordered word cues. The media clock drives highlights. An explicit word tap seeks the audio.

Optional transcription/server.py and transcription/ctc_service.py are separate Python inference paths. The CTC acoustic model is distinct from Whisper. The existing Android CTC bridge contacts loopback. This path is outside the fully embedded offline configuration. The desktop Wails/Go player has its own frontend and seeker.

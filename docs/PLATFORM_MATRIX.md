# Platform evidence
| Target | Evidence | Remaining validation |
|---|---|---|
| Android arm64 | VERIFIED for APK install, WebView shelf, local storage, reading, media seeking and linked playback on Xiaomi 24091RPADG. Java/JNI model loading, PCM and silence detection implemented. | Profile CPU and Vulkan separately. Verify selected model, restart, memory, accessibility and offline behavior. |
| Android x86_64 | SUPPORTED BUT UNTESTED for current native ASR. Gradle includes this ABI. | Run same WAV fixture on emulator, record acceleration fallback. |
| Windows desktop | Separate Wails/Go player and frontend. Mobile feature parity UNKNOWN. | Test playback and seeker on desktop; verify packaging and notices. |
| iOS, Flutter targets | No build targets in repository. Flutter analysis and widget tests NOT APPLICABLE. | Product decision before a port. |
| Live microphone | UNKNOWN as a product requirement. Current reader aligns prerecorded audio. | Verify capture permissions only if microphone input enters scope. |
| Dynamic color, flat accessible shelf | UNKNOWN for current target. | Validate with Android accessibility services and reduced-motion settings. |

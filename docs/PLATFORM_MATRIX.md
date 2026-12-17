# Platform evidence
| Target | Evidence | Remaining validation |
|---|---|---|
| Android arm64 | VERIFIED for APK install, WebView shelf, local storage, reading, media seeking and linked playback on Xiaomi 24091RPADG. Java/JNI model loading, PCM and silence detection implemented. | Profile CPU and Vulkan separately. Verify selected model, restart, memory, accessibility and offline behavior. |
| Android x86_64 | Flutter, CPU Whisper, linked reading, page attachment and seek acknowledgements tested on a two-core emulator. See [validation](IMPLEMENTATION_STATUS.md). | Test longer sustained playback and reference accuracy. |
| Windows desktop | Separate Wails/Go player and frontend. Mobile feature parity UNKNOWN. | Test playback and seeker on desktop; verify packaging and notices. |
| Flutter | Android target, Dart analysis and widget tests. No iOS build target. | Current ARM device testing and accessibility review. |
| Live microphone | UNKNOWN as a product requirement. Current reader aligns prerecorded audio. | Verify capture permissions only if microphone input enters scope. |
| Dynamic color, flat accessible shelf | Flutter tests cover Android palette roles independent of brightness, selection and narrow layouts. | Validate with Android accessibility services and reduced-motion settings on physical devices. |

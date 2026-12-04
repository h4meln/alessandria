# Playback and recovery

**Dependencies.** Native feasibility and preceding functional milestones.

**Scope and preservation.** Preserve word taps, media clock and persisted offsets. Re-anchor by token or paragraph independently of pagination.

**Validation.** Device playback trace with forward/backward taps, pause and process restart.

**Completion gate.** One seek per tap, none during follow; reopening restores confirmed timing and reading position.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

December 4 device check on 0.4.75, Xiaomi 24091RPADG. DUNE played continuously from 77.00 to 145.06 seconds across display pages 8 and 9 with zero seeking events. The highlight displayed 46 distinct strings between 81 and 100 seconds. Three physical-input simulations used Android WebView touch events. Each triggered one seek and resumed playback: cura 27.250 s, stabilire 28.165 s, peggio 131.007 s. The harness restored the original position. These observations cover flow and tap handling; individual word timing can still differ from the narrator.

## Three-page startup, version 0.4.79

On Xiaomi 24091RPADG, with DUNE paused at 25 seconds, the queue processed the next three displayed pages and stopped at 70% with playback paused. The run log spanned 10:39:20–10:43:34 UTC. The previous 1:32 repair rejected a clip with 29% word error. The revised path retains exact independently timed phrases, reuses the playback-clock MP3 prefix and gives previously confirmed timestamps precedence. The standalone tiny Q5_1 fixture took 13.218 seconds on four CPU threads for 11 seconds of audio. The isolated Vulkan probe was killed. An independent ONNX acoustic probe returned emissions in 3.94 seconds but aborted during native finalization and was excluded from the APK. An exact word-tap check on the installed build produced one seek each at 27.250, 28.1654 and 131.006599 seconds.

This run fails the full-confirmation and autoplay acceptance gate. A probe reporting no new compatible timestamps does not establish that the corresponding ebook words are absent from the recording.

## Tablet validation on 0.4.98

Version 0.4.98 passed the opening gate on the tablet with existing saved evidence. A single preparation request at 25 seconds resolved the remaining six words and started playback automatically in about 13 seconds. Rendered pages 8–10 each had zero unresolved tokens. Page 11 preparation started during playback. This measures checkpointed startup. No cold-start time is established.

# Native worker lifecycle

**Dependencies.** Native feasibility and preceding functional milestones.

**Scope and preservation.** Retain JNI and checkpoint files. Verify cancellation, repeated starts and resource disposal before changing model selection.

**Validation.** Android assembleDebug and repeated start/cancel/restart instrumentation.

**Completion gate.** No lingering worker or native context after cancellation; memory returns to a stable plateau.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

## Tablet validation on 0.4.98

The full native job resumed on APK upgrade and advanced with the launcher foregrounded. Priority audio windows ran while the reader was paused, without moving the playback clock. Thermal or power-saving conditions reduce the worker count. The separately provisioned Italian model and native runtime were verified on Xiaomi 24091RPADG.

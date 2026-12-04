# Native worker lifecycle

**Dependencies.** Native feasibility and preceding functional milestones.

**Scope and preservation.** Retain JNI and checkpoint files. Verify cancellation, repeated starts and resource disposal before changing model selection.

**Validation.** Android assembleDebug and repeated start/cancel/restart instrumentation.

**Completion gate.** No lingering worker or native context after cancellation; memory returns to a stable plateau.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

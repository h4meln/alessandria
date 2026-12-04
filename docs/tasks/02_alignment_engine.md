# Incremental alignment

**Dependencies.** Baseline audit.

**Scope and preservation.** Preserve confirmed words, exclude contradictory evidence and correct decoder offsets using overlapping token windows.

**Validation.** node --test reader/tests/alignment.test.mjs

**Completion gate.** Require deterministic anchors through repetition, skips and overlap. Validate live highlighting against independent recording timestamps.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

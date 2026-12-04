# Shelf rendering

**Dependencies.** Baseline audit.

**Scope and preservation.** Keep rigid book faces, viewpoint and virtualization. Add a flat accessible path if verification confirms it is missing.

**Validation.** Measure frame timing during scroll and long press with ASR active.

**Completion gate.** Correct spine receives each touch, fixed perspective during scroll, low-motion and keyboard traversal pass.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

## Tablet validation on 0.4.98

Five checked-in screenshot baselines passed at the target widths. The alternate flat list supported keyboard selection of the last of 36 synthetic books. Tablet long-press selected the intended DUNE spine during transcription. Frame timing across the interaction had a 16.7 ms 95th percentile and a 124.9 ms maximum.

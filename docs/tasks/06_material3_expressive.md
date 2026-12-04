# Adaptive reader design

**Dependencies.** Baseline audit.

**Scope and preservation.** Extend shared theme, icon and motion rules. Retain legible full-screen reader and existing touch targets.

**Validation.** Capture 360, 600, 840, 1200 and 1600 CSS-pixel layouts and run contrast/accessibility checks.

**Completion gate.** Stable golden images at all five widths and accessible controls with large type and reduced motion.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

December 4 browser layout pass on dark reader assets. The library, dialogs and both players were exercised at 360, 600, 840, 1200 and 1600 CSS pixels. Settled-dialog viewport overflow assertions and the linked transport horizontal bounds check passed. Screenshots were captured. Golden-image comparisons, assistive-technology checks and contrast measurements are still outstanding.

## Tablet validation on 0.4.98

Dark layouts for the library, dialogs and readers were exercised at 360, 600, 840, 1200 and 1600 pixels. The linked reader exposed separate page and full-book progress during the tablet playback checks.

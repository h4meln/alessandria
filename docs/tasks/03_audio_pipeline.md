# PCM and speech boundaries

**Dependencies.** Native feasibility and preceding functional milestones.

**Scope and preservation.** Retain MediaCodec decoding. Verify 16 kHz conversion, bounded windows and measured pauses.

**Validation.** Exercise WhisperEngine on silence, speech and stereo fixtures.

**Completion gate.** At window joins verify monotonically increasing timestamps, bounded buffers and zero duplicated boundary tokens.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

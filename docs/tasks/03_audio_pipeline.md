# PCM and speech boundaries

**Dependencies.** Native feasibility and preceding functional milestones.

**Scope and preservation.** Retain MediaCodec decoding. Verify 16 kHz conversion, bounded windows and measured pauses.

**Validation.** Exercise WhisperEngine on silence, speech and stereo fixtures.

**Completion gate.** At window joins verify monotonically increasing timestamps, bounded buffers and zero duplicated boundary tokens.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

## Tablet validation on 0.4.98

A hardware PCM comparison recovered 448,000 identical samples after jumping over checkpointed MP3 packets. The replay retains decoder warm-up. The fixture with speech followed by silence completed to EOF after interruption.

# Offline validation

**Dependencies.** Native feasibility and preceding functional milestones.

**Scope and preservation.** Exercise linked reading without the Python companion. Preserve the optional tools separately.

**Validation.** Record network attempts during airplane-mode startup, alignment, seek, pause and resume.

**Completion gate.** No external inference or loopback calls in offline mode. Multi-page playback, recovery, accessibility and resource checks pass.

**Boundary.** Keep changes within this milestone. See the platform matrix for untested targets and the implementation status for outstanding risks.

## Tablet validation on 0.4.98

On build 0.4.98 the playback clock advanced from 77 to 145 seconds across pages 8–9 and from 239 to 298 seconds across pages 10–11. Both runs recorded zero unsolicited seeks. Tapping cura, stabilire, peggio, frasi, Thufir, CHOAM and Landsraad each triggered one seek. The tap on frasi landed within the acoustic interval for parole. These checks sample the opening and later pages, not the entire recording.

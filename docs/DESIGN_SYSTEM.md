# Reader and library design

The dark reader uses Material Web icon buttons, sliders and progress indicators. Shared icons and accessible names live in `reader/src/interface.js`. Reader controls use connected page-navigation buttons, a separate reading-tools group and a compact linked-audio transport. The standalone player shares the play, pause and directional 15-second skip controls. On narrow screens, the page-layout selector stays with the reading tools.

The shelf uses rigid CSS faces and a saved viewpoint. The flat-list view supports keyboard navigation. The shelf visual regression suite includes five reference widths. The reader and player were also checked at 360, 600, 840, 1200 and 1600 CSS pixels, including functional standalone playback and skip checks on the narrowest layout. Real-device DUNE testing uses the Xiaomi 24091RPADG.

The reading appearance sheet saves line spacing per book. Both audiobook transports preview time during a scrub and seek once on release. Playback speed is saved with the audiobook.

On the touch shelf, a 44 CSS pixel sideways pull brings the cover fully forward. A stationary 160 ms hold also extracts the book. Vertical swipes scroll the library. Selection uses the original finger coordinate so Android's enlarged touch targets cannot substitute a neighboring spine.

In the touch shelf, either horizontal direction can start extraction. Reversing the same drag pushes the book back immediately, including after the finger travels past full extension. The spine slides clear before the cover pivots. Release near full extension opens details after a short settling motion. An incomplete pull settles back onto the shelf. The reduced-motion setting skips the release animation. At the screen edges the shelf measures the projected front board to keep the complete cover visible.

A lateral swipe over the shelf now extracts each book crossed by the finger. The preceding books return as the sweep continues. A stationary hold still engages the individual pull. Sweeping uses the projected corners of each resting spine, including the tilted spine and the two separate stack levels. Horizontal books use their spine thickness as their stacked height.

Shelf slots, 3D models and the detail view share one page-count scale, including the same minimum readable spine and maximum thickness. Books without a count use a fixed fallback. Folder-linked books measure missing counts in the background while the library is open. For reflowable books the measured count uses the reader's document sections and remains independent of font size and viewport width.

The right viewpoint uses a 24-degree yaw. Each shelf uses the same parallel projection, with the left end receding. Parallel shelf edges stay parallel at every scroll position. During a sweep the entire book translates along the shelf normal. Horizontal and tilted books keep their resting orientation. A stationary hold can reveal the front cover. When a row enters view, its books slide inward along that same axis with staggered starts. Placement replays on re-entry and on returning to the library. A horizontal drag that starts after a stationary hold switches to sweeping as soon as it crosses into another slot. Touching the row interrupts placement immediately, and reduced motion skips it.

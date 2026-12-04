# Reader and library design

The dark reader uses Material Web icon buttons, sliders and progress indicators. Shared icons and accessible names live in `reader/src/interface.js`. Reader controls use connected page-navigation buttons, a separate reading-tools group and a compact linked-audio transport. The standalone player shares the play, pause and directional 15-second skip controls. On narrow screens, the page-layout selector stays with the reading tools.

The shelf uses rigid CSS faces and a saved viewpoint. The flat-list view supports keyboard navigation. The shelf visual regression suite includes five reference widths. The reader and player were also checked at 360, 600, 840, 1200 and 1600 CSS pixels, including functional standalone playback and skip checks on the narrowest layout. Real-device DUNE testing uses the Xiaomi 24091RPADG.

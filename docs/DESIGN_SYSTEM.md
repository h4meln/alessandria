# Reader and library design
Keep the dark Material Web buttons, slider and progress components registered in reader/src/main.js. interface.js supplies shared icons and accessible names. material.css, reader-layout.css and immersive.css style the shelf, player and reader overlays. The shelf uses rigid CSS faces and a saved viewpoint. shelf.js packs and interacts with rows. Preserve the spine target while the visual object moves.

Existing phone/tablet dark-layout checks cover two viewport sizes. Five-width golden baselines, keyboard traversal across virtualized rows, contrast measurements, reduced-motion behavior and a selectable flat shelf still need independent verification.

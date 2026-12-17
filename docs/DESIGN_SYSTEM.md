# Reader and library design

## Android 0.6.4

The EPUB reader retains the text and offsets of every paragraph, including separate verse lines. It reads author alignment, text indents, font scales, emphasis, spacing and inset margins. Visible indentation is a layout placeholder. Tap, note and highlighting coordinates are converted back to the original text. On narrow columns, indentation and inset widths are limited and prose switches to start alignment to avoid large gaps between words. Short stanzas stay together where possible. Right-aligned credits can move to the next page along with the final lines of the quotation. This covers common book styles and does not implement every CSS property.

The wallpaper swatch uses [Android dynamic colors](https://developer.android.com/develop/ui/views/theming/dynamic-colors) on Android 12 and newer. It is independent of the light, dark and OLED controls. The accent and surface refresh when the app returns to the foreground. The selected reading font applies to the app and resets earlier per-title font overrides. A new per-title choice lasts until the global font changes again.

The player places a Material flower button over the shared skip controls. The pencil lifts out of the toolbar with a short line showing its color. The book inspector rotates once when opened unless motion is reduced. Touch stops the preview and allows manual rotation.

System, Light and Dark use icon toggles with accessible names. OLED has a separate rounded card. Toggles and swatches follow the [Material 3 Expressive selection shapes](https://github.com/material-components/material-components-android/blob/master/docs/components/CommonButton.md). The selected control gets squarer corners while its peers remain round. Android draws the three system buttons over the active surface, with light or dark icons chosen for contrast. OLED uses a black surface. Fullscreen reading keeps the system bars hidden.

The Android interface uses Flutter Material 3. Theme seeds, contrast and surface roles live in lib/design.dart. The settings routes in lib/preferences.dart use a shared group shape, selectable density and font previews. Standard Material sliders own gestures, semantics and the thumb. The audio slider paints a wave on its played track using the playback clock. Other progress indicators show work completion. A dotted underline marks estimated speech. Solid highlights indicate matched or corrected words.

The original instrument drawings are packaged as small raster assets. Binding styles are shared between the flat shelf and 3D models. See [the reader guide](READER.md) for user controls.

## Earlier browser design

The dark reader uses Material Web icon buttons, sliders and progress indicators. Shared icons and accessible names live in `reader/src/interface.js`. Reader controls use connected page-navigation buttons, a separate reading-tools group and a compact linked-audio transport. The standalone player shares the play, pause and directional 15-second skip controls. On narrow screens, the page-layout selector stays with the reading tools.

The shelf uses rigid CSS faces and a saved viewpoint. The flat-list view supports keyboard navigation. The shelf visual regression suite includes five reference widths. The reader and player were also checked at 360, 600, 840, 1200 and 1600 CSS pixels, including functional standalone playback and skip checks on the narrowest layout. Real-device DUNE testing uses the Xiaomi 24091RPADG.

The reading appearance sheet saves line spacing per book. Both audiobook transports preview time during a scrub and seek once on release. Playback speed is saved with the audiobook.

On the touch shelf, a 44 CSS pixel sideways pull brings the cover fully forward. A stationary 160 ms hold also extracts the book. Vertical swipes scroll the library. Selection uses the original finger coordinate so Android's enlarged touch targets cannot substitute a neighboring spine.

In the touch shelf, either horizontal direction can start extraction. Reversing the same drag pushes the book back immediately, including after the finger travels past full extension. The spine slides clear before the cover pivots. Release near full extension opens details after a short settling motion. An incomplete pull settles back onto the shelf. The reduced-motion setting skips the release animation. At the screen edges the shelf measures the projected front board to keep the complete cover visible.

A lateral finger sweep or cursor pass extracts books in spine order. One book reaches full extension at a time. The current spine follows the finger or cursor immediately, including on reversal. The two most recently crossed books can trail it as they slide back. A stationary hold still engages the individual pull. Sweeping uses the projected corners of each resting spine, including the tilted spine and the two separate stack levels. Horizontal books use their spine thickness as their stacked height.

Shelf slots, 3D models and the detail view share one page-count scale, including the same minimum readable spine and maximum thickness. Books without a count use a fixed fallback. Folder-linked books measure missing counts in the background while the library is open. For reflowable books the measured count uses the reader's document sections and remains independent of font size and viewport width.

All shelves use the leftmost viewpoint of the original slider, a fixed 32-degree yaw with parallel projection. All book formats have the same cover height. Parallel shelf edges stay parallel at every scroll position. During a sweep the entire book translates along the shelf normal. Horizontal and tilted books keep their resting orientation. A stationary hold can reveal the front cover. When a row enters view, its books slide inward along that same axis with staggered starts. Placement replays on re-entry and on returning to the library. A horizontal drag that starts after a stationary hold switches to sweeping as soon as it crosses into another slot. Only the extracted book leaves the placement queue. A vertical scroll preserves placement for its neighbors. Closing details preserves the shelf, and reduced motion skips placement.

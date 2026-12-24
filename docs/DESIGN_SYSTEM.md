# Reader and library design

## Library and playback surfaces

The library uses a rounded-square lighthouse [FAB menu](https://developer.android.com/develop/ui/compose/components/fab-menu) with four actions at a time. It omits the current destination and places the background job indicator on Activity. At a card radius of 32 dp the launcher and its close button reach their maximum corner radius of 18 dp. Menu actions have fully rounded ends and appear in sequence from the launcher. It uses Flutter Material controls, keeps Back and scrim dismissal, and leaves room for scrolling at large text sizes. In Settings the button shares the pinned action row so it cannot cover switches. Reading and listening views have their own toolbars.

Illustrated sheets clip the artwork once at the modal edge. The handle, title and close button share the header. On short screens the header scrolls with the content. Plain paper removes the decorative background. Selection controls apply preferences immediately. A separate confirmation remains for destructive actions.

The theme supplies the primary, secondary, surface and corresponding foreground colors. Generated covers share one dune landscape. The title and author determine a stable choice of six palettes. A headphones badge distinguishes a linked audio edition. Jackets are drawn at display time and never written over cover files. The grid reserves a common height for the artwork and up to two lines for each title. All spines on the flat shelf have the same height at a given text scale. The full 3D shelf uses its original texture path.

Android uses [transient navigation bars](https://developer.android.com/develop/ui/views/layout/immersive) throughout the app. Reading pages also hide the status bar. Android handles the bottom-edge swipe and the automatic dismissal. When the keyboard closes, the app restores the current mode after [Android’s one-second delay](https://api.flutter.dev/flutter/services/SystemChrome/setEnabledSystemUIMode.html). Find in book fades in as a full page so that only the results area needs to resize for the keyboard.

The linked transport uses grouped directional controls with smaller inside corners, a single-step compact layout and the folded player. Scrub previews use offsets in the current narration map. No seek is sent during the preview. The right-hand clock can show remaining listening time at the current rate. Dotted underlines identify estimates in both the text and the preview.

## Drawing and chapter openings

Pencil case, Margin rail, Split controls and Thumb fan share the same tools, ink preferences and page history. The realistic instruments and symbols use the artwork from the drawing proposals. The two favorite tools appear first. Tool selection is visible through position or shape as well as color. The rail and fan can switch hands. Split controls fit short windows where the rail or fan would obscure the page.

On illustrated pages the source heading remains available for search and narration. The number uses a small tracked DM Sans label above a right-aligned Instrument Serif title. An extended caption adds space above the landscape. Freehand points are mapped back to the original page when saved. A page with older freehand marks retains its previous geometry.

## Book details and the linked reader

The details row adapts [Material 3 button groups](https://m3.material.io/components/button-groups/overview). The first button takes the selected reading tool, the middle action opens the title, and one unambiguous linked recording adds Listen. Listen uses the Material cookie shapes. A press changes the shape and shares space with its neighbors. At larger font sizes the actions stack with their full labels.

Each selected jump unit has independent back and forward targets. The shorter time and finer text unit sit closest to Play. A short directional spring moves the content inside a fixed touch target. Follow the [Material expressive motion guidance](https://m3.material.io/blog/m3-expressive-motion-theming) for interruptible spatial motion. Reduced motion bypasses resizing and movement. Android floating-point playback rates are matched at hundredths for display, while the synchronization clock keeps its original precision.

Corner sizes are proportional to the card radius for grouped buttons, panels and library cards. Inner joins stay smaller than exterior corners. Compact chip spacing preserves the 48 dp touch area. The folded transport belongs inside the reader. Last opened is the library’s only resume card and includes playback controls when a recording is active.

## Android 0.6.6

The EPUB reader retains the text and offsets of every paragraph, including separate verse lines. It reads author alignment, text indents, font scales, emphasis, spacing and inset margins. Visible indentation is a layout placeholder. Tap, note and highlighting coordinates are converted back to the original text. On narrow columns, indentation and inset widths are limited and prose switches to start alignment to avoid large gaps between words. Short stanzas stay together where possible. Right-aligned credits can move to the next page along with the final lines of the quotation. This covers common book styles and does not implement every CSS property.

The System colors switch on Customize uses [Android dynamic colors](https://developer.android.com/develop/ui/views/theming/dynamic-colors) on Android 12 and newer. It is independent of the light, dark and OLED controls. The accent and surface refresh when the app returns to the foreground. The selected reading font applies to book text and resets earlier per-title font overrides. The interface keeps DM Sans for controls and Instrument Serif for display titles. All screen styles inherit the selected app palette. A new per-title choice lasts until the global font changes again.

Home, mini and reader transports share a filled Material icon button with the library's flower shape. The player places it over the shared skip controls. The selected drawing tool sits above a short line. Each ink swatch has a contrasting outline. The book inspector continues to revolve around its vertical axis after the introduction, pauses for manual rotation and respects reduced motion. On the 3D shelf a stationary hold previews a book. Tap or sweep and release to inspect it.

System, Light and Dark use icon toggles with accessible names. OLED has a separate rounded card. Toggles and swatches follow the [Material 3 Expressive selection shapes](https://github.com/material-components/material-components-android/blob/master/docs/components/CommonButton.md). The selected control gets squarer corners while its peers remain round. Android draws the three system buttons over the active surface, with light or dark icons chosen for contrast. OLED uses a black surface. Fullscreen reading keeps the system bars hidden.

The Android interface uses Flutter Material 3. Theme seeds, contrast and surface roles live in lib/design.dart. The settings routes in lib/preferences.dart use a shared group shape, selectable density and font previews. Standard Material sliders own gestures, semantics and the thumb. On Android the playback track uses Google's [LinearProgressIndicator](https://developer.android.com/reference/com/google/android/material/progressindicator/LinearProgressIndicator) with the Material 3 Expressive Wavy style. Flutter provides interaction and the handle. The wave stops moving during pause and when motion is reduced. Other progress indicators show work completion. A dotted underline marks estimated speech. Solid highlights indicate matched or corrected words.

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

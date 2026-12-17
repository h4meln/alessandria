# Material 3 Expressive in Alessandria 0.6.7

The visual reference is [Google Design’s introduction](https://www.youtube.com/watch?v=n17dnMChX14&t=2s) and the [component overview](https://m3.material.io/blog/building-with-m3-expressive#66c25e92-7560-479f-9e09-f8d41b63d4ec). At two seconds a shape morphs inside a circular container. The opening sequence shows loading feedback. The player uses that animation on Play.

## Library and theme

The [Flutter migration guide](https://pub.dev/packages/material_ui) covers imports, localization and legacy dependencies. Alessandria already used the standalone package. App code, tests and the Android probe import `package:material_ui/material_ui.dart`. The app uses `GlobalMaterialLocalizations.delegates`. The [1.14.0 changes](https://pub.dev/packages/material_ui/changelog) include the contained indicator and 2025 typography.

Enabling Material 3 alone leaves several older defaults in place. In `lib/design.dart`, both light and dark themes select Material 3 Expressive for filled, outlined, elevated, text, floating action and icon buttons. They use `Typography.material2025` and the selected reading font. Selected states, touch feedback, interaction states and accessibility come from the controls. The app supplies palette seeds, system colors, contrast, OLED surfaces, typeface, density and the settings corner preference.

## Component inventory

| Surface | Library components | App decisions and exceptions |
|---|---|---|
| Play, Pause, Resume | `IconButton.filled`, `IconButton.filledTonal`, `MaterialShapeBorder`, `MaterialShapes.cookie9Sided`, `LoadingIndicator.contained` | The player uses the library's nine scallops and medium or large button sizes. The shape named `flower` has a different outline. The loader uses its default polygon sequence, timing, container and theme. |
| Transport | Wide tonal icon buttons, `MenuAnchor`, `MenuItemButton`, `TextButton`, `BottomAppBar` | A stack puts the two 15-second controls underneath the central action. The side buttons reserve room for that action. Flutter 1.14 has no single playback or expressive connected button group widget. |
| Progress and seeking | Android Material Components 1.14.0 [LinearProgressIndicator](https://developer.android.com/reference/com/google/android/material/progressindicator/LinearProgressIndicator) with `Widget.Material3Expressive.LinearProgressIndicator.Wavy`, Flutter `Slider` | Android supplies the wave. Flutter supplies one interactive slider with a vertical handle, elapsed time semantics and dragging. The wave is decorative and excluded from accessibility. The portable fallback is the regular Material track. |
| Reading | `AppBar`, `BottomSheet`, `Slider`, `FilledButton.tonalIcon`, `IconButton` | The bottom sheet leaves page gestures available. The painted page owns hit testing for side taps, double taps, notes, annotations and karaoke. Estimated timing keeps its separate visual treatment. |
| Drawing | `IconButton`, `Slider`, `showModalBottomSheet` | Existing pen art, lift and underline remain. Each tool keeps its own width. Color buttons use a visible outline for black and white. |
| Library | `AppBar`, `Badge`, `SearchBar`, `FloatingActionButton`, `FilterChip`, `InputChip`, `RadioGroup`, `RadioListTile`, `MenuAnchor`, `Card.filled`, `ListTile`, `InkWell` | Shelf geometry, book spines, cover art, 3D interaction and the reading card are specific to books. A selected library filter scrolls into view and has squared corners with no check. |
| Customize, themes and language | `SwitchListTile`, `IconButton.filledTonal`, selectable `FilledButton`, `RadioGroup`, `Radio`, `SearchBar`, `Slider`, `AlertDialog` | Mode and contrast use selectable states. OLED keeps a distinct rounded card. The palette swatches and preview illustrate the actual chosen colors. System colors have their own switch. |
| Imports, storage, updates, activity, details and about | `Card.filled`, `ListTile`, `SwitchListTile`, `CircleAvatar`, `LinearProgressIndicator`, menus, dialogs, sheets and buttons | Group corners, import badges, byte counts, link actions and book information describe local data. Android controls installation, notifications and system file pickers. |

## Playback checks

The Play command is dispatched in the tap callback. The loader remains visible for 760 ms so a fast local resume shows a morph. During slower preparation Android reports a pending play request. The button stays mounted and accepts Pause during the animation. Reduced motion skips the animation. The transcription job flag and word seeking are separate from this feedback.

`test/interface_test.dart` covers the stock shape, button themes, stable hit area, immediate Play and Pause, slow preparation, reduced motion, narrow layouts, theme changes and sort controls. Android verification also checks the native wave, which is absent in Flutter widget tests. The app preserves its own page, annotation and 3D rendering. The introduction is a visual reference for these surfaces, and does not provide a complete Flutter reader implementation.

# Linked reading validation on Android

Version 0.4.98 was installed on the Xiaomi 24091RPADG. The DUNE opening spans printed pages 8 through 10 in the tested layout.

- Requesting playback at 25 seconds with the three-page buffer at 99% triggered local repairs. Playback started automatically about 13 seconds later. The reader then processed page 11. Inspection of the rendered word ranges found zero unresolved words on each of pages 8, 9 and 10. Two verified omissions had separate markers.
- A physical touch on printed “frasi” produced one seek to 214.67 seconds and displayed spoken “parole” with an 87% match score. These scores rank evidence and do not represent calibrated probabilities.
- The full native job recovered its persisted checkpoint on installation and continued beyond 4 hours 49 minutes of DUNE. The three-page percentage and the whole-audiobook percentage have separate meanings. A short stereo fixture completed to EOF after checkpoint recovery. Complete DUNE EOF and the three-page lead throughout all 20 hours have not been observed.
- Five reference screenshots exercise shelf widths from 360 to 1600 pixels. The flat book list supports keyboard navigation and large type. The reduced-motion visual checks and the 14 alignment regressions passed.
- The Italian acoustic runtime is included. Testing used the separately provisioned quantized Italian model described in tasks/01_native_whisper_spike.md. The bundled Whisper tiny model works independently.
- Playback and seeking on the test tablet in airplane mode contacted only the Android WebView asset origin. Other GPUs and device families remain unverified.

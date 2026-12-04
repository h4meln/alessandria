# Linked reading validation on Android

Version 0.4.98 was installed on the Xiaomi 24091RPADG. The DUNE opening spans printed pages 8 through 10 in the tested layout.

- Requesting playback at 25 seconds with the three-page buffer at 99% triggered local repairs. Playback started automatically about 13 seconds later. The reader then processed page 11. Inspection of the rendered word ranges found zero unresolved words on each of pages 8, 9 and 10. Two verified omissions had separate markers.
- A physical touch on printed “frasi” produced one seek to 214.67 seconds and displayed spoken “parole” with an 87% match score. These scores rank evidence and do not represent calibrated probabilities.
- The full native job recovered its persisted checkpoint on installation and continued beyond 4 hours 49 minutes of DUNE. The three-page percentage and the whole-audiobook percentage have separate meanings. A short stereo fixture completed to EOF after checkpoint recovery. Complete DUNE EOF and the three-page lead throughout all 20 hours have not been observed.
- Five reference screenshots exercise shelf widths from 360 to 1600 pixels. The flat book list supports keyboard navigation and large type. The reduced-motion visual checks and the 14 alignment regressions passed.
- The Italian acoustic runtime is included. Testing used the separately provisioned quantized Italian model described in tasks/01_native_whisper_spike.md. The bundled Whisper tiny model works independently.
- Playback and seeking on the test tablet in airplane mode contacted only the Android WebView asset origin. Other GPUs and device families remain unverified.
## Later-page checks on 0.4.101

A 12-second capture of the tablet audio output at ten minutes corroborated the full sequential transcript. Older sample clocks placed the reader several pages early. The reader now rejects cues contradicted by a sequential phrase and reads targeted MP3 clips on the source frame clock. The three opening pages still showed zero unresolved words. The later 80-second playback run produced 68 distinct highlighted words at the one-second observation interval and zero unsolicited seeks. Some individual observations still differed from the independent transcript. The tested layout showed page 15 at ten minutes. Taps on “sinistra” and “verdi” sought once to 611.33 and 665.64 seconds respectively.

The transcription card has separate page readiness and whole-book progress. On the tablet the elapsed audio and native progress continued updating. Checked screen widths of 360, 600, 840, 1200 and 1600 CSS pixels showed no horizontal overflow of the card. The whole book was still processing at the time of the checks.
The isolated Android decoder comparison at 600 seconds verified all 448,000 recovered samples against sequential decoding. The targeted 24-second clip also matched sequential PCM up to its final 40 ms, excluded for end-of-stream decoder padding. At one hour, a separate 38-second DUNE run followed page 52 without unsolicited seeks; observed highlights included “ragazzo”, “rabbia” and “Questa” at the corresponding independently transcribed words.

## Reader controls and later DUNE passages on 0.4.104

Build 115 was installed on the Xiaomi 24091RPADG. The standalone play, pause, rewind and forward controls passed functional checks. The linked reader transport and preparation card fit across all five reference widths. All 16 alignment tests passed.

In a captured two-hour passage on page 101, 28 acoustic anchors synchronized the recording with the source. At the midpoint of 29 high-confidence decoded words, the displayed word matched 20 times. Short adjacent words and joined recognition tokens accounted for several mismatches. A separate playback run across the same position recorded 33 distinct highlighted words at one-second sampling and zero unsolicited seeks. Earlier opening pages 8–10 each had zero unresolved words.

Tapping “megalopoli” previously sought to 7227.89 seconds. In build 115 the same touch sought to 7227.61, about 63 ms before the measured onset. “Rabbia” sought to 3610.846, about 13 ms after its onset. Each tap generated one seek. The estimated “favoloso” tap started playback immediately, and its captured output began with that word. Approximate timestamps and bounded lead-in remain distinct from verified acoustic onsets.
At one hour on page 52, the same capture procedure found 26 clock anchors and 15 exact midpoint highlights out of 28 checked words. Both samples used acoustic recognition of tablet output. Neither is a whole-book accuracy estimate.

## Reader and shelf checks on 0.4.105

On the Xiaomi tablet, comparing the displayed word to independently decoded Italian audio at word midpoints yielded 21 exact matches across 28 observations near one hour and 23 across 26 near two hours. Edition differences and recognition errors can affect these counts. These samples do not establish whole-book accuracy. The sequential DUNE job had processed over six hours at test time.

At a narrow spine boundary, Android initially delivered the drag to the adjacent book. On build 118 the same coordinate extracted the visually touched book to full extension, release opened its details, and a vertical gesture left details closed. Desktop Chromium layout checks covered widths from 360 through 1600 CSS pixels.

## DUNE and shelf motion on 0.4.106

On the Xiaomi tablet, a reversed drag produced rendered depths of 143.5, 71.8 and 0 CSS pixels. After full extraction, release opened the touched book. Reversing to zero and releasing kept details closed. The Chromium regression also checks that the board fits a 360-pixel viewport.

The final alignment implementation was checked against two 12-second captures of DUNE on the Xiaomi using the local Italian acoustic runtime. Case-insensitive exact matches at measured word midpoints were 23/26 near one hour and 27/29 near two hours. Spellings, merged recognizer tokens and missed short words can still differ. These are sampled comparisons, not accuracy over the entire audiobook.

# Linked reading validation on Android

## Flutter 0.6.23 · Audiobooks and settings

On the Android 16 VoiceReview emulator, the updated library retained its connected folder, five existing titles and an ebook pairing. Rescanning found a sixth title. The standalone player reopened the test M4B at 1:09:34 in chapter three, with the selected 1.25× speed. Marking the title finished and returning it to in progress preserved the listening position.

The chapter parser handled six chapters in both Nero and QuickTime fixtures. A recording without an index remained seekable as a single track. Widget tests cover narrow screens, chapter seeking, the sleep timer, theme shapes, settings navigation and management of previously installed alignment models.

## Flutter 0.6.22 · Linked reading and EPUB layout

The reader checks for a unique phrase before skipping unspoken front matter. The matching words survive timing adjustments at silence boundaries. Retimed words retain the estimated style. A fresh start measures continuous coverage from the spoken passage while the recording stays paused. A manual page turn pauses narration. Automatic page turns keep playing.

On a Redmi 23030RAC7Y, the isolated Android test app used the bundled Whisper CPU backend with a local Italian EPUB and its 8 h 16 min MP3. The recording omits printed introductory material. On a fresh run, Play now became available after about 27 seconds. Automatic playback started after 54 seconds with 51 seconds of continuous support. Both a fresh run and a replay joined the same word at 17.00 seconds. The fresh run crossed the two previous interruptions at 47 seconds and 1:42 and turned two pages automatically. A manual swipe paused the recording at 2:27.9. This check covers the opening of the recording.

The Flutter suite covers the localized library filters, a single resume action group, paragraph reconstruction, chapter artwork, phrase matching and buffer ownership. Two private EPUBs were also checked at three layout widths. The test media and device screenshots stay outside the repository.

## Flutter 0.6.21 · Library, reader and updates

The stable Android build includes the personalized Material 3 library, linked player, chapter illustrations and drawing overlays. The flat bookshelf uses equal-height spines. Generated covers share one dune scene with a palette chosen from the title and author. Reader search keeps its header in place when the keyboard opens.

Automatic update discovery reads the GitHub release list without starting a download. Manual checks ask before interrupting playback, transcription, an import or an open book. Alessandria checks availability and permission first, then waits for the current import item and saved progress before downloading. The download uses the Material 3 Expressive circular wave. Android retains installation confirmation.

On an Android 16 Pixel 9a emulator, a separate app with simulated release metadata and byte counts displayed the automatic announcement, opened Updates, animated the native ring, paused, cancelled a stop request and resumed after confirmation. The Java transfer tests used local fixture bytes to check partial downloads, range handling, retries and checksum rejection. These checks do not exercise a live Android installer upgrade.

## Flutter 0.6.20 · Recovering a damaged narration clock

A transcript can match the right text while assigning implausible times to consecutive phrases. A few milliseconds for a long run of words followed by several seconds for a single word can survive a chronological check. In Standard timing, the reader now looks for both errors between two independently supported phrases. It subtracts recorded silence when testing the slow interval and stops searching at sustained, normally paced speech. Manual and acoustic corrections take precedence.

The reader rebuilds only the bounded interval, using speech weights and recorded pauses. For intervals over 56 words or 24 seconds, continuous follow and direct seeking through the reconstructed gap require a compatible sequence of recorded breaks. The reconstructed words retain estimated timing. A separate check allows two adjacent recognized words less than 105 ms apart when the surrounding phrases support their pace. Neither change requires editing a transcript or reimporting a book.

### Redmi Note 12S, Android 15, arm64

A temporary signed test used the existing Italian Dune I transcript in Standard mode. The comparison used red and green annotations and only Part III violet annotations. Marker colors and positions were used solely for selecting test cases. The reader receives no marker data when building its timeline.

For Part III, 202 distinct words were marked across the three colors, with some overlap. Before the fix, 66 of 67 red words required another search. After the fix, all 202 word requests issued the expected direct seek command. Across 1,712 simulated clock samples at 60 ms intervals, including the edges of the ranges, there were no holds or backward jumps. The test drove the reader on the phone with an in-memory player. It measures the commands and highlight decisions, without measuring sound output or physical tap latency.

### Independent timing comparison

We matched speech from the source Italian MP3 to the EPUB in overlapping 18-second windows on a Windows PC with an Intel Core i7-9750H, ONNX Runtime CPU, two threads, and an Italian int8 wav2vec2 model. The same independently recognized word onsets were compared against the old and new Redmi timelines. These are model-based timing estimates. Words without a reliable comparison were excluded.

| Part III markers | Words compared | Median absolute difference before | After | Worst after |
| --- | ---: | ---: | ---: | ---: |
| Violet | 103 of 109 | 2,410 ms | 95 ms | 466 ms |
| Red | 61 of 67 | 6,660 ms | 89 ms | 519 ms |
| Green | 27 of 28 | 192 ms | 83 ms | 272 ms |

The median difference across 533 nearby unmarked words remained 88 ms. Across 4,433 sampled positions, no word that previously supported direct replay lost that ability. The tests cover the saved transcript and selected passages. New transcription and other editions can produce different recognition errors.

## Flutter 0.6.19 · Playback through marked passages

The reader keeps one viewport when controls or appearance settings open. The drawing toolbar collapses without changing the instrument. The page label reads the current layout and shows the total once pagination is complete. Folder scans recognize matching cover files before filtering standalone images. The native Material wavy indicator now allows waves across the full progress range. Previously the upper amplitude threshold stopped them after 3%.

Standard timing can now project a search backwards using the pace between two independently located passages when the narrator skips an introduction. A slow search gets up to two deadline extensions only as speech narrows the distance to the requested word. The projection guides the next search and does not count as a verified word time.

### Redmi Note 12S, Android 15, arm64

A temporary signed build used separate library records, actual playback and Flutter double taps on rendered word boxes. We sampled the player and highlighted page at roughly 140 ms intervals and checked internal playback against the source MP3s. The timing figures include the wait for recognition and buffering after the second tap. They measure when the player first reported playback, without measuring speaker latency.

- Italian Dune I, existing full transcript, Standard timing. Seven starts covered ten previously marked problem ranges. All ten audio samples matched the original recording by normalized cross-correlation (0.937 or higher over 1.4 seconds each). All seven starts were playing at the first check, 141–145 ms after the second tap. No unexpected pause or off-page highlight was observed across 220 samples. Individual word onsets can still differ from the recording.
- Italian Dune II, empty transcript, whisper.cpp tiny Q5_1 CPU, Standard timing. The first request took 97.1 s, the nearby tap 141 ms and the far jump 67.0 s. The first and far estimates were corrected by about 1,225 s and 53 s before playback. The far jump initially highlighted the preceding word and reached the target within 281 ms of the first playing sample. The three runs covered 2, 3 and 5 displayed pages respectively. All 156 sampled highlights stayed on the current page with transcription active. The longest uninterrupted run lasted 33 s. The audio comparison covered its beginning and later pages. The recording ended a few seconds before the last highlight. Sampled app PSS reached about 335 MiB. The handset had over 3 GiB available during the run.

### Constrained emulator

Android API 36 x86_64, two virtual cores, 2,019,268 KiB guest RAM, same untranscribed Dune II and CPU backend. The first, nearby and distant starts took 120.6 s, 179 ms and 124.7 s. Playback crossed 1, 3 and 4 page boundaries with no observed loss of follow. PSS sampled during the distant passage was about 270 MiB. The emulator used a silent audio output. Audio comparisons were performed on the physical phone.

## Flutter 0.6.18 · Replaying matched passages

Highlighted phrases are ordered by book position with a named marker dot and optional color filters. The ordinary text search limit no longer hides annotations. Highlight colors are never inputs to the production matcher.

Standard timing uses surrounding speech to validate short gaps for both following and seeking. It checks pace, duration, distance and independent cues on both sides. A gap of five or more words at less than 105 ms per word can indicate a collapsed decoder interval. When reliable phrases surround it, the reader rebuilds the uncertain stretch using word weights and pauses. The saved source transcript and manual corrections remain intact. These estimates retain their distinct highlighting. Genuinely unsupported audio can still pause the reader.

A first tap can now continue a productive search past five probes. The deadline and visited-window checks bound the search. Backward searches can estimate pace from the remaining recording when the narrator skipped introductory text. As older clips leave the 48-window cache, the reader retains compact measured word times for the linked edition, up to 4,096 entries. A mismatched text signature or conflicting fresh timing invalidates a saved entry.

### Private fixture checks

The Redmi Note 12S ran Standard timing on the completed Italian Dune I transcript. The baseline allowed direct seeks at 12 of 145 marked problem words and 23 of 55 adjacent comparison words. With the new code the phone issued 200 direct commands to a simulated player, with zero holds and zero differences from the reconstructed timeline in 1,205 playback steps at 80 ms intervals. An offline Flutter replay also crossed ten simulated page boundaries in the problem passages. These are control-flow tests. They do not measure speaker latency.

An independent Italian wav2vec2 int8 pass on the Windows host (Intel i7-9750H, ONNX Runtime CPU, two threads) found comparable onsets for 117 of the 145 problem words in the private MP3. Median absolute disagreement was 126 ms, the 90th percentile was 492 ms and the maximum was 1,073 ms. The reference is another model estimate.

On the same host, whisper.cpp tiny Q5_1 CPU under WSL with two threads decoded Italian Dune II against the full EPUB. Three simulated taps starting independently with no transcript each located a passage after three probes. Across three excerpts from 20 overlapping 24-second windows, direct seek coverage rose from 752 to 848 of 848 words. After removing the windows and rebuilding from 5,261 bytes of serialized timing entries alone, the same words remained available. Exact onset accuracy and live phone transcription speed need separate measurements.

## Flutter 0.6.17 · Repeated words and gaps in speech

### Matching and playback

A short recognition window compares overlapping three-word sequences across decoder segments. Each sequence votes once per candidate position. Nearby votes can agree even if the recognizer added or dropped a word. When two distant passages have equal support the reader can try another window. A successful search still needs word timings or close phrases on both sides of the tapped word. Verified taps keep their direct seek path.

The playback and read-ahead checks now recognize short gaps between separate recordings. Each side needs a cluster of at least four timed words. The distance, pace and duration must agree, with upper limits of 48 words and 18 seconds. Playback follows the existing audio clock through the gap. It never jumps over the recording. A pending recognition window can also give ongoing playback up to eight seconds from the last measured phrase. Neither rule promotes an estimate to a verified cue. Longer unsupported stretches still pause audio and highlighting together.

Standard timing lets a pending nearby window finish and checks farther ahead on the last recovery attempt. When recognition is slow, queued 24-second windows overlap by five seconds. The shared model and queue size are unchanged.

### Live Dune checks

On a Redmi Note 12S with Android 15, Standard timing and bundled Whisper tiny Q5_1 on CPU, the private Italian Dune EPUB and MP3 were linked at 1×. Transcription was active at 10–11%. Android reported thermal status 2. A double tap on a common word on page 141 played from 5,774.820 to 5,904.127 seconds through page 144. A distant tap on the same word on page 260 started with a provisional time of 10,627.659 seconds. It moved silently to 10,808.144 seconds after about 80 seconds and started playing after about 110 seconds including prefill. Playback reached 10,929.439 seconds on page 262. Both runs ended with a manual pause. These observations cover 129 and 121 seconds of playback, respectively.

Repeating the second tap after matching produced an Android playing state within about 80 ms of issuing the second tap command. This measures the transport response. Short internal audio samples correlated with the source MP3 at 5,774.835 and 10,808.184 seconds. An independent Italian wav2vec2 int8 ONNX Runtime CPU pass on the Windows host estimated word onsets of 5,774.992 and 10,808.172 seconds. The near tap included the end of the preceding word. The distant replay began on the selected word.

### Offline comparison

The Windows host (Intel i7-9750H, WSL, whisper.cpp tiny Q5_1 CPU, two threads) decoded 19 overlapping 24-second samples from the same private MP3. Both matchers received identical windows and the full EPUB. A check every 50 ms over 209 seconds starting at 5,115 seconds found 9.3 seconds of unsupported playback in 0.6.16 and none in 0.6.17. Neither version had a gap over 114 seconds starting at 9,322 seconds. All 247 sampled frequent words that had reference times could seek directly in both builds after decoding. The sampled words occur at least 100 times in the text.

Against the independent reference, absolute differences on the first excerpt (418 comparisons) changed from 152 to 148 ms at the median and from 598 to 625 ms at the 95th percentile. On the second excerpt (34 comparisons) both builds measured 142 ms and 652 ms respectively. The reference is itself an estimate. Improved coverage does not guarantee more accurate timings for every word.

### Low-memory runs

The separate Android 16 x86_64 probe used two virtual CPUs, about 2 GiB of RAM, Standard timing, bundled tiny Q5_1 Whisper on CPU and the full private Italian Dune EPUB and MP3. Every attempt used a fresh book ID with no existing transcript. Emulator audio output was disabled.

Applying pressure before the first matching clip finished caused two timeouts. With a helper holding up to 768 MiB, almost all swap was in use. A second run capped at 352 MiB also reached the 145-second word-check timeout with zero returned clips. Android System UI became unresponsive during this stress test. The reader kept audio paused at the unverified position.

In a third run the helper and a critical memory trim started only after playback began. Android acknowledged the tap on word 904 in 146 ms. The position changed from 332.110 to 338.430 seconds after about 85 seconds. Playback began after a further 47 seconds of prefill. The reader followed pages 19–22 for 62.881 seconds while matching ahead. It ran out of support and paused at 401.311 seconds. New matches arrived and the reader resumed automatically at that same timestamp about 62 seconds later. The probe stopped on page 23 at 414.569 seconds with 174 highlight frames and no page mismatches. Available RAM fell to 333 MiB and sampled peak PSS was 263 MiB. This checks page attachment and recovery. The decoder could not sustain uninterrupted real-time listening on this setup.

## Flutter 0.6.16 · Matching ahead during linked reading

### Standard timing

A new destination that needs a word check stays silent at the corrected position while the reader matches the following passage. A tap on an already verified word remains a direct seek. The reader shows the number of seconds of continuous support and offers **Play now**. At normal speed the initial goal is 38 seconds. A slow result alone cannot start playback. Normal page following plans up to three pages ahead, bounded to 65–150 seconds of audio or the end of the recording. The planning horizon is not a guarantee of how much has been transcribed.

One native worker shares the existing model between checkpoint transcription and short overlapping windows. Its queue holds the current clip and two more requests. A jump can discard the queue. The worker allows a brief handoff after an urgent request so a full checkpoint does not automatically take precedence over a newly located passage. Screen-off listening can continue requesting windows while the session is alive. Hiding a waiting reader cancels automatic resume.

Two measured runs in one clip can support following across a short interior omission if their word counts and timestamps agree. The renderer keeps estimated timings distinct. A passage match does not turn a guessed word into an instant seek anchor. A real hole in the visible reader still stops audio and highlighting together.

### Dune checks

The private fixture was the same Italian Dune EPUB and MP3. On the Redmi Note 12S with Android 15 and 0.6.14, the visible reader stayed paused at 5,125.011 s after the song while transcription was active. The phone then locked.

For a separate local comparison, the Windows host (Intel i7-9750H, WSL, whisper.cpp tiny Q5_1 CPU, two threads) supplied ten 24-second windows spaced 16 seconds apart to the Flutter matcher on an excerpt. Starting at 5,115 s, the earlier support rule left a gap from 5,193.0 to 5,196.7 s. The new rule covered the passage continuously to 5,275.71 s. Both runs had the same 321 measured word comparisons with a separate Italian wav2vec2 int8 ONNX Runtime CPU reference (median absolute difference 132 ms, p95 528 ms). This measures coverage with results already available. It cannot establish live decode speed or exact word accuracy.

The page 21 check used a different passage near 338 s. With several tokens misheard at the boundaries, the earlier local replay left a roughly two-second gap starting near 380 s. Replaying seven short samples with the revised same-clip tests kept coverage from 338.430 s to 423.120 s. Each damaged boundary still requires three timed hits in order, an adjacent pair and a distinctive word. The shorter extension allows at most four seconds and checks the number of decoded tokens against the intervening text.

### Live low-memory probe

The Android 16 x86_64 emulator ran with two virtual CPUs, about 2 GiB of RAM, Standard timing, bundled tiny Q5_1 Whisper on CPU, the full private Italian Dune files and no existing transcript. The probe double-tapped printed word 904 and recorded Android's audio clock and the rendered page of each new highlight. An allocation helper reduced available memory during the initial part of each run, and the app received a critical memory trim. The emulator ran with audio output disabled, so these checks cannot verify audible synchronization on the Redmi.

The 0.6.15 test build acknowledged the double tap in 49 ms. It moved the silent seek from 332.110 s to 338.430 s in about 48 seconds, then waited 55 seconds for more matching speech. It played 49.846 seconds from page 19 through page 22 and paused at 388.276 s. It resumed there automatically after 81 seconds. The probe recorded 129 highlight frames with zero page mismatches. Available RAM fell to 315 MiB and sampled peak PSS was 275 MiB. This emulator was slower than real time. The stress allocation ran for about 200 seconds and had been released before automatic resume.

In the emulator's saved live results, silence correction shifted several word onsets by more than 100 ms. Their rank correctly dropped to estimated. Testing the whole EPUB with the first four windows reproduced the 376.928–379.878 s hole. The reader now determines passage membership after conflict resolution and before adjusting for silence, then rechecks both endpoints against the resulting clock. With those same four windows the first unsupported point moved to 388.260 s. With seven windows it moved to 411.327 s. Estimated times do not become measured times.

### Physical phone

On the Redmi Note 12S the 0.6.15 test build resumed the existing 8% transcript. A double tap on page 126 started the requested passage. The Android clock was 5,123.200 s. Three short windows of internal playback matched the same MP3 at 5,123.207 s, with normalized correlations above 0.99. We heard the selected word and the next sentence. This is a decoder check. It measures the position in the file independently of word accuracy. A later hold at 5,145.385 s took about 118 seconds to resume automatically. Android reported thermal status 2. Normal power limits remained enabled.

The 0.6.16 revision applies the same checks to sequential speech as well as requested clips. During a merge it uses at most one temporary byte per word for the sequential runs. The resulting evidence uses one bit per word. It prioritizes the next clip earlier when the last decode was slow.

After that refill, playback advanced for 112 s on 0.6.15 through page 129 with no pause observed before the test stopped it. On 0.6.16 the same nearby tap gave the same spoken result and 7 ms difference against the player clock. It still paused after about 22 seconds, then resumed after 18.8 seconds at 5,145.528 s. The two runs had different amounts of cached timing information. Their wait times are observations, not a controlled speed comparison.

With 0.6.16 still transcribing, a fresh tap well beyond the checkpoint on page 226 initially projected 9,039.277 s. Five checks located the word. The first playing session reported 9,322.805 s, 173 ms after the independent CPU word estimate (9,322.632 s). The wait including prefill was about 179 seconds. The short internal recording started during playback. Its first audible sample correlated to 9,325.562 s in the source and the words agreed with the visible passage. The reader continued from page 226 to 228 until paused by the test at 9,404.984 s, about 82 seconds of uninterrupted listening. This is longer than the 37 seconds visible in the prefill indicator just before playback. The Redmi used the bundled Whisper tiny Q5_1 CPU backend in Standard mode. These samples do not demonstrate uninterrupted playback for an entire book.

A repeat double tap on page 126 after background repairs played from 5,123.200 s to 5,211.845 s without an observed stop. The test paused playback and restored the original position at 5,125.011 s on page 126 with transcription active. Static analysis and 114 Flutter tests passed. The private fixture and device recordings are excluded from version control.

## Flutter 0.6.14 · Audio after double taps

### What the player clock missed

The Redmi Note 12S (Android 15) reported the requested position even when it decoded a different passage. The tables for 0.6.12 and 0.6.13 below measured the player clock. Those measurements alone cannot establish what a listener heard.

The fixture was the same private Italian Dune EPUB and 20 h 31 min MPEG-2 Layer III recording. The 128 kbit/s constant-rate MP3 has an Info frame with a 100-entry byte seek table. Each unit of its 8-bit scale represents about 289 seconds. The phone's first seek landed at almost exactly 200/256 of the requested position, consistent with an interpolated table whose first entries are 0 and 2. Playback now uses a descriptor range after that metadata frame when the MPEG headers, sample rate, frame count and audio byte count agree. This needs at most 4,106 bytes of positional reads per open. The original source, its permissions, and the transcription clock are unchanged. Xing/VBR and unrecognized sources retain normal playback.

### Listening comparison

Short internal playback samples were taken with Dune in front and the microphone off. We listened and correlated multiple windows with an independent FFmpeg decode of the original recording on the Windows host. The last column is a separate estimate of the printed word onset from Italian wav2vec2 int8 with ONNX Runtime CPU on an Intel i7-9750H. All values are seconds.

| Tap | 0.6.13 clock | 0.6.13 sound | 0.6.14 clock | 0.6.14 sound | Word estimate |
| --- | ---: | ---: | ---: | ---: | ---: |
| Nearby | 338.047 | 264.153 | 338.052 | 338.049 | 338.492 |
| Distant, first occurrence | 6912.058 | 6843.385 | 6912.058 | 6912.068 | 6912.432 |

The before samples used a paused transcription. The first 0.6.14 build used Standard timing with Whisper tiny Q5_1 CPU transcribing during playback. These were previously checked words. Correlation exceeded 0.99 in the first two windows of each comparison. The clock discrepancy fell from 73.894 and 68.673 seconds to about 3 and 10 ms. This measures decoder seeking. The selected words still had roughly 0.44 and 0.36 s of preceding speech. A further double tap **during** playback returned to the selected word at 6958.765 s (reference 6958.812 s). The highlight followed the passage across two page changes, including the previous hold point at 6953 s. Samples of the foreground process reached 358707 KiB PSS in the first distant run. The user's phone had about 3.5 GiB available. No artificial memory load was applied to the phone.

### First visit to an unverified passage

An additional backward jump was initially estimated at 5690.006 s, around 35 seconds early. The first build kept the player paused but exhausted the checks. Local whisper.cpp 1.8.3 tiny Q5_1 CPU replays using the Android token grouping on the Windows host under WSL showed two successive split words. The revised matcher recognizes a dropped doubled consonant in a long split word and an elided article with a restored vowel followed by corroborating words. Unmeasured times retain their estimated status. If no phrase has been heard, searches explore adjacent windows in both directions. The original playback position stays paused until the phrase check succeeds.

The next 0.6.14 test build reused the recorded checkpoint. The tap started playing after about 24 s at 5725.251 s against a reference of 5725.352 s. A short internal sample and the screen confirmed that the spoken and highlighted sentence matched. At 5730.436 s both stopped. The pause was acknowledged again at 5730.549 s. The passage did not recover. Replaying the same area locally showed eight missed words including proper names between runs of measured words, taking about three seconds. Standard timing now permits following up to eight estimated words over at most 3.6 s when three consecutive measured words are present on each side. The extra allowance does not apply to a direct word seek. A paused passage also needs at least 550 ms of support ahead before automatic resumption to prevent a one-tick restart.

### Final phone retest

The final APK used the same saved checkpoint. A repeat jump started at 5725.251 s and the recording matched 5725.247 s. On reaching the gap, the player paused at 5730.209 s, resumed automatically at 5730.250 s after about 25.6 s, and followed onto the next page. On another double tap the player was already playing on the first observation. Its clock showed 5725.269 s, the recorded sound matched 5725.274 s, and the independent word estimate was 5725.352 s. The moving highlight reached the name and followed onto the next page. Playback continued through the previous hold for the full 18.8 s test. The internal sample included the name and the next line. PSS sampled during the repeated jump reached 345924 KiB. No new isolated low-memory phone run or fresh transcription reset was performed.

The Java frame index and header tests passed with a 16 MiB heap on the host. A separate header check on the full recording selected the 1182365988-byte audio range at byte 28478 under the same limit. This heap limit applies only to the Java file checks. Static analysis and 106 Flutter tests passed. The phone was returned to the original page and 325797 ms with playback and transcription paused. The transcription checkpoint advanced during testing. The private test recordings and screen captures were removed.

## Flutter 0.6.13 · Standard timing during transcription

### Redmi Note 12S, Android 15

Installed 0.6.12 over 0.6.11 and then 0.6.13 in place. The connected phone used Standard timing with the optional pack absent. The fixture was the owner's linked Italian Dune EPUB and 20 h 31 min MP3. Tests resumed the existing Whisper tiny Q5_1 CPU checkpoint and verified that the transcription service was active while reading. No library reset or manufactured memory pressure on the phone.

The comparison uses MediaSession positions and the visible reader. The reference is an independent Italian wav2vec2 int8 decode of the same MP3 with ONNX Runtime CPU on a Windows Intel i7-9750H. These are model estimates. No speaker output was recorded.

- In 0.6.12 the nearby tap started at 338.455 s against a 338.492 s reference. The reader paused repeatedly near 344.6, 359.6 and 371.5 s. The last hold lasted over a minute. A distant tap reached 6473.615 s against 6473.492 s after 22.3 s of checking. It played eight seconds before a further hold of about 50 s.
- In the first 0.6.13 build, playback crossed pages 12–14 and all three previous hold points. It ran about 94 seconds after the nearby tap before a 3.8 s automatic hold and recovery at 431.7 s. The nearby start was 338.049 s, 443 ms early. The checkpoint had advanced since the earlier test, so this is not a controlled comparison of recognition quality. Sampled peak process PSS was 399801 KiB on 0.6.12 and 354770 KiB in the first 0.6.13 run. These maxima include different cache states.
- A fresh tap near 6912 s started with a 6935.107 s prediction. Playback stayed paused. Five checks failed to confirm a repeated word. A nearby word started at 6907.739 s against a 6907.912 s reference. Following crossed onto the next page but also encountered long holds. One recovery took approximately 81 s. This led to the additional boundary repair below.

### Corrections

The standard queue looks ahead for the first unsupported speech, using overlapping 24 s windows. An acknowledged pause has up to three checks independent of the recent queue. Interactive clips borrow the existing worker between checkpoint batches. The same worker and model are reused. Short clips now return sustained silence boundaries. A distant retry uses heard neighbours, can widen the clip and keeps the selected word pinned until verification or cancellation. A paused Fine seek accepts a precise clock or decimal seconds.

A local replay used the project's whisper.cpp 1.8.3 tiny Q5_1 CPU model with the Android token grouping logic on short clips of the same recording. The recognizer sometimes fused two words or moved the break between them. The matcher checks short character sequences between neighbouring matches, retaining only the measured group onset. Internal boundaries remain estimates. Overlapping clips can supply a second measured onset if a small clock difference would otherwise discard it. With seven overlapping clips the target onset was 6912.350 s against a 6912.432 s reference. A clip with insufficient agreement stayed unverified.

### Final phone retest

The signed 0.6.13 APK (201) was installed over the test build. Standard timing remained selected. Whisper continued transcribing while listening. The phone retained earlier clips. These are repeat jumps, so they measure reuse of verified work and do not establish cold seek speed.

| Double tap | Player start | Reference | Difference |
| --- | ---: | ---: | ---: |
| Previously checked distant word | 6473.615 s | 6473.492 s | +123 ms |
| First occurrence of the previously unresolved word | 6912.058 s | 6912.432 s | −374 ms |
| Nearby word on page 171 | 6969.838 s | 6969.872 s | −34 ms |

Android reported playing on the first observation after each double tap. Page 157 advanced to 158. From the repeated word the highlight followed pages 169, 170 and 171. At 6953.165 s the player paused for 40.446 s. It resumed at 6953.343 s and the highlight returned on the correct page. Other holds lasted 11.527 s and 15.646 s. Some gaps were interrupted by the next navigation or tap. Playback was not continuous. The highest sampled PSS during this run was 367084 KiB. At the end both jobs were paused and the original page 12 and Android position 326065 ms were restored. The checkpoint advanced to about 1%.

### Low-memory runs

A temporary offline Android 16 x86_64 emulator had two cores and 1.93 GiB RAM. Each isolated probe opened the same private Dune files with fresh IDs, no transcript or model pack, and one Whisper CPU thread. The two scheduled runs included an additional memory load and a critical trim. At 7, 45 and 117 seconds the probes tapped word indices 904, 911 and 16266. Both 0.6.12 and the first 0.6.13 build acknowledged the taps, but neither completed verification in those intervals. Both transcribed 40 s sequentially. Peak sampled process PSS was 260709 and 263963 KiB respectively. This schedule did not establish uninterrupted playback on a 2 GB device.

With the final build and one uninterrupted tap on word 904, Flutter dispatched the seek in 5 ms, painted the selection in 38 ms and received Android's paused acknowledgement in 76 ms. The initial estimate was 332.110 s. The full decoder was working on the opening when the tap arrived. Corrected playback started 121.894 s after the tap at 338.430 s, 62 ms before the independent reference. The reader followed three more words on page 20, then held again at 340.099 s. The test ended while still checking. Peak sampled PSS was 313730 KiB. The pressure helper held 288 MiB near the end. This is a stress test on an emulated CPU. The waiting time is unsuitable for instant uncached seeking.

Dart analysis and 103 Flutter tests passed. The reader assets were built before packaging. The v3 signature matches the previous Android certificate. The private books, recognition outputs and captures are excluded from the APK and source tree.

## Flutter 0.6.12 · Keeping the player with the reader

On a Redmi Note 12S (Android 15) running 0.6.11, the user demonstrated linked reading with their Italian Dune audiobook. We sampled the app window and Android MediaSession during the demonstration. Highlighting disappeared repeatedly in the same part of the opening. The final frames showed no highlight while the media session reported playback after seeks to 118.781, 149.854 and 162.877 seconds. The listener confirmed audio kept playing. These are reported player positions. The capture did not record the speaker output, settings or exact finger coordinates.

A local cross-check used the matching MP3 and EPUB with Italian wav2vec2 int8 on ONNX Runtime CPU (Windows, Intel i7-9750H). The audio around 149.85 s and 162.88 s corresponds to the visible passage. Correcting a global offset would not fix a missing highlight.

### What changed

- Word checks use the explicitly enabled on-device aligner even while full-book transcription is idle. No background transcription job is started by a word check. Without an available checker or sufficient timing evidence, the foreground reader pauses and offers an explicit audio-only choice.
- Browsing to another page pauses linked playback. A narrator-driven page turn continues playing. Command serials prevent a late pause response from taking ownership of a newer tap. A completed match that arrives before Android acknowledges a seek waits for that acknowledgement.
- Measured words within a located phrase can seek immediately. Unverified destinations stay silent during verification. The existing distinction between confirmed words and dotted estimates remains.
- The page button gives a provisional number with ≈ until earlier sections have been measured. It then displays the exact number and adds the total at completion. The session can reuse two bounded lists of page boundaries when Android hides or shows the system bars. Memory pressure releases the layout cache. Placeholder page counts are excluded from the saved position.

- A buffered gesture can interrupt the 84-second opening scan. Complete chunks of the interrupted scan can guide the next probe during this session. They do not replace the saved map. Play at zero can join a verified opening phrase within the first 30 seconds if the book has unprinted introductory audio. This rule never moves a paused mid-book clock or an explicit scrub.
- Short decoded clips carry only the edges of sustained quiet back to the reader along with their word cues. For an estimated sentence opener between acoustic cues, the end of the silence can be a better estimate than stretching the word across that silence. No recognized or manual timing is displaced. The next unsupported interval takes priority over a small, already bracketed gap.

### Verification

97 Flutter tests passed. Dart analysis reported no issues. A Windows Flutter layout test covered all 358 sections of the private Dune EPUB with no dropped text across the page boundaries. The test style and viewport produced 1,388 pages. Counts vary with typography and screen size.

Android runs used a disposable Android 16 x86_64 emulator with two virtual CPUs, 1.93 GiB RAM, Android MediaPlayer, single-thread Whisper tiny Q5_1 and CavaAlign v1 int8 on single-thread ONNX Runtime Android 1.32. The fixture was the 201,665-word Italian Dune EPUB linked to the full 20.5-hour MP3. The test began with zero saved transcript rows and included a separate memory-pressure process and RUNNING_CRITICAL trim. Tap latency measures the time from the second pointer up to dispatch or the Android clock acknowledgement. The reference is independent speech recognition, with no measurement of physical speaker latency.

An early run with heavy emulator boot activity took 63.55 s to recover a far tap. Three other taps were superseded while awaiting verification. A later run after changing the opening scan followed all 368 sampled word positions on the visible page, including pages 351–355, but estimated a short sentence opener at 32.616 s. The independent model placed it at 33.612 s. A standalone check of the final Java silence detector found speech returning at 33.620 s in the corresponding recording. The runs have different system loads and gesture schedules, so their times cannot isolate the effect of the opening-scan change.

The final build was tested with taps on ordinals 126, 136, 436 and 14256, at 9.5, 55, 78 and 145 seconds after the initial Play request. These are elapsed test times. No reference timestamps were supplied to the reader.

- The first word was requested at a provisional 53.979 s. The player stayed paused until confirmation at 29.140 s, 52 ms before the independent reference, with a wait of about 22 seconds.
- The sentence opener first displayed a dotted estimate at 33.622 s. The next verification located it at 33.580 s, 32 ms before the independent reference. The nearby tap painted in 10 ms and Android acknowledged playback in 59 ms. The reader passed the previous dropout at 40.7 s.
- A jump to word 436 corrected 146.190 s to 149.840 s in 8.5 seconds, 12 ms before the reference. When coverage ran out later, the player stopped at 153.152 s and 165.138 s and resumed from those exact positions. The holds took about 6.1 s and 4.8 s respectively.
- The far word painted in 7 ms. The device deferred the first two checks for resources. Playback started 29.22 seconds after the tap, corrected from 5,168.191 s to 5,725.340 s. The independent model placed the word at 5,725.352 s. This cold jump still has a substantial wait.

All 348 sampled word changes were on the displayed page. The final run followed pages 7–8, 14–17 and 351–354. For the 254 verified word observations also covered by the independent reference, absolute onset differences had a median of 32 ms, 90th percentile of 52 ms and maximum of 72 ms. This comparison excludes unsupported words and estimates. The lowest observed MemAvailable was 301,960 KiB and the peak sampled probe PSS was 322,925 KiB. Whisper had processed 40 seconds by the end, so the sequential job alone was behind real time. Local checks supplied coverage for distant passages.

The release APK passed signing and content checks, upgraded 0.6.11 in place on the isolated emulator and launched. The Xiaomi demonstration covered 0.6.11 only. The new build was not installed on the user's phone.

## Flutter 0.6.11 · Pausing both audio and highlighting

### Why karaoke could run ahead

The previous reader moved along an estimated timeline even if the spoken phrase had ended. A saved transcript could also supply the initial word for a new slider position before verification. In the 0.6.10 stress test this displayed the wrong passage for about 17 seconds.

When matching is active, the reader now prepares an unconfirmed slider destination silently. If speech runs out of matched text during playback, Android pauses and supplies the actual stopped position. The reader clears the moving highlight and checks that position. A new play command requires local evidence at the same clock position. Intervening taps, a pause, turning pages, leaving the reader or canceling the check supersede that request. Listen only opts out of following.

Forced alignment requires local acoustic evidence or a manual timing. A short gap inside a supported phrase may contain up to six unmeasured words between confirmed timings at most 3.2 seconds apart. Those words retain their dotted underline. This prevents a false stop inside the reported Halleck sentence. The tighter checks for a word selected by double tap still apply. The standard path uses recognized speech during transcription.

### Live validation

The release-mode reader probe ran on a two-core Android 16 x86_64 emulator with 1.93 GiB RAM. It played the private 20.5-hour Italian Dune MP3 with Android MediaPlayer and the 201,665-word EPUB while Whisper tiny Q5_1 transcribed on a single CPU thread. CavaAlign v1 int8 used ONNX Runtime Android 1.32 with one CPU thread. The test included 74 synthetic transcript rows, the low-memory helper and a critical memory trim. The external reference used Italian wav2vec2 int8 and ONNX Runtime CPU 1.31.1 on a Windows i7-9750H with two threads. These model estimates measure differences from the media clock. They exclude physical speaker latency.

Both taps dispatched in 1–2 ms. The two deliberately incorrect saved positions were 60.352 and 61.112 seconds early. The reader kept audio paused during the searches. Confirmed playback began after 25.291 and 10.916 seconds, with clocks 32 and 52 ms earlier than the independent model's estimates. Words with already confirmed timings have a direct path.

| Playback check | Observed behavior |
| --- | --- |
| First jump through the Halleck sentence | Pages 351–355 in order. The next clip finished during a 116 ms pause at 5,734.867 seconds. Android resumed at exactly the stopped clock. |
| Second word jump | Pages 220–224 in order with one-word steps. |
| Slider seek with deliberately wrong timing | Playback and highlights waited at 7,180.000 seconds for 7.539 seconds. Android reported the same clock when playback restarted. The reader followed pages 443–447 without first displaying an unrelated passage. |
| Initial check at the start of the recording | Superseded by the first deliberate tap. The canceled check never resumed the opening audio. |

No highlights advanced during a confirmed hold. Across the three passages, the median absolute differences between the player clock at a highlight change and the reference were 83, 80 and 82 ms respectively. The 95th percentiles were 232, 182 and 164 ms. The largest observed difference was 1.032 seconds. The reference covered 131, 153 and 142 observations respectively. The 225-second run logged 459 highlight changes and zero off-page samples. App PSS peaked at 303 MiB with a minimum 295 MiB of available memory. The sequential transcription checkpoint reached 40 seconds.

This is a stress test of specific passages. It cannot establish whole-book accuracy or physical-phone performance. The Xiaomi was unavailable. The measured run used forced alignment. Standard recognition and cancellation behavior also have automated tests.

### Reader controls

Page navigation no longer shows a progress track or layout percentage. The selected drawing tool rises through the rim of the case with a contour in the same color. Widget tests check all four tools at 320 dp. A 360 dp Flutter rendering was also inspected.

## Flutter 0.6.10 · Word checks with a saved transcript

### Cause and fix

The reader in [0.4.153](https://github.com/h4meln/alessandria/tree/d35c54a) held uncertain requests while it located a phrase. It ranked manual corrections first, then located speech, then saved transcription. Version 0.6.9 could accept an old timestamp before checking the recording. Even when the audio search succeeded, a group of nearby transcript times could veto its result.

The new compact path prepares an uncertain seek silently and keeps the selected word visible. A new search keeps the nearest heard words on both sides of the target across attempts. It uses up to five clips and waits up to 75 seconds, with a final ten seconds for a pending merge. A manual correction or a word already confirmed in a located phrase can play immediately. Play now overrides a pending check. Cancellation or a failed check leaves the player paused.

A located clip needs at least twelve corroborated cues. Playback requires the requested word or a narrow gap bracketed by measurements and six nearby supported words. A short gap still has an estimated time. When six or more overlapping measurements establish a clock conflict, the reader excludes nearby weak timestamps from the working timeline and estimates the gaps until rolling matches arrive. This leaves the saved transcript and manual edits intact. Without this step a development build started correctly but then skipped 151 words in both test passages.

### Live validation

A separate release-mode probe used the app's Android MediaPlayer, reader and recognition code. The private fixture was the Italian Dune EPUB with 201,665 words and the 20.5-hour MP3. The Android 16 x86_64 emulator had two cores and 1.93 GiB RAM. It received a critical memory trim while a separate process held memory for up to 200 seconds. Whisper tiny Q5_1 ran on one CPU thread during playback. CavaAlign v1 int8 used ONNX Runtime Android 1.32 with a single CPU thread. The optional large Italian pack was absent.

The [probe instructions](../tools/live_reader/README.md) describe the deliberately misdated transcript. The reference came from separate offline Italian wav2vec2 int8 inference on a Windows i7-9750H with ONNX Runtime CPU 1.31.1 and two threads. The emulator had no access to the reference. The figures compare the Android player clock with model-estimated speech onsets. They exclude speaker latency and have no human timing labels.

| Double tap by word ordinal | Initial clock error | Time to confirmed playback | Corrected error | Pages followed |
| --- | ---: | ---: | ---: | --- |
| 14256, reported passage | −60.352 s | 25.425 s | −32 ms | 351–355 |
| 8753 | −61.112 s | 8.769 s | −52 ms | 220–224 |

The reader dispatched both taps within the first millisecond after gesture recognition. Android acknowledged silent preparation in 51 and 42 ms. The times in the table end at the first rendered frame after the corrected playback acknowledgment. A first check can be slow, especially during layout and transcription. These waits describe deliberately incorrect saved positions on this emulator.

In the first 52 seconds after the first jump, the reader logged 144 highlight changes. The largest step between consecutive logged words was two. During the 65 seconds after the second jump, all 167 highlights advanced in single-word steps. Of these two sequences, 131 and 158 observations had independent references. Median absolute differences between the reference and the player clock at the highlight change were 89 and 80 ms. The 95th percentiles were 191 and 184 ms. Outliers reached 807 and 993 ms.

For a separate hands-off check, the probe moved the player to 7,180 seconds without selecting a word. The old clock initially showed pages 447 and 448. The first request deferred under memory pressure. The first measured highlight within two seconds of the reference arrived 16.885 seconds after the seek. Playback continued and the highlight moved back to page 444. It then followed pages 444 through 447 in order. From that measured recovery onward, the median absolute difference at highlight change was 77 ms across 121 observations with independent references.

The probe ran for 225 seconds from first play, with 496 highlight changes and zero off-page samples. That last count only measures whether a highlighted word was visible. The player can still be in the wrong passage before a correction. The app peaked at 314 MiB proportional set size and available memory fell to 295 MiB. The transcription checkpoint reached 40 seconds. This test exercises an active transcription worker with simulated stale data, and does not establish real-time transcription speed or accuracy across the whole book. The physical Xiaomi was unavailable.

### Reading layout

The reported Halleck sentence ended at the boundary of an internal section. Pagination now moves complete lines to a very short final page where possible. A local check of the private EPUB across 36 combinations of width, height and type size preserved the text in order and left at least ten words on the page containing the target. Go to page prioritizes the count and displays progress until the layout completes. The audio control combines Flutter's Material slider handle with the Google Material 3 Expressive wavy progress indicator on Android.

## Flutter 0.6.9 karaoke checks

### Why a far tap missed

A tap supplied a provisional word and a time calculated from text length. The previous compact search refused to relocate the spoken passage while that word was pinned. The standard clip queue could move the requested clip to the current playhead before the recognizer started. An Android seek acknowledgement at the requested time and a visible highlight were both compatible with playing the wrong chapter.

### What changed

- Word checks keep the ordinal separate from the estimate. The player gets the first seek immediately. If the nearby evidence is insufficient, the reader requests audio at the destination, finds a passage, and refines the next search around the original word on the updated clock. Estimates alone cannot cause a second seek. A match needs six supported words nearby and either the selected word or a short gap bracketed by measured words. Estimates in a gap keep their dotted underline.
- Only a correction over 900 ms restarts playback. The check stops after five attempts or a time limit of 75 seconds with compact alignment and 145 with the slower standard path. Manual navigation, a new tap, a pause and a document change invalidate the request. The opening scan and stale compact probes yield their worker after a distant jump.
- The compact path first tries 14 seconds, then can widen to 24 seconds. Ordinary playback checks a rolling window, allows broad reacquisition without a strong phrase nearby, and periodically checks beyond the predicted page. It never uses an ordinary playback check to restart audio. Rolling updates keep the latest passage locations within the existing 32-window bound.
- The default recognizer reuses one Whisper worker. It can check up to two extra 16-second word clips between normal priority windows. Recognition can lag well behind real time under pressure.
- A sparse MP3 frame index stores one byte offset per 1,024 frames. File identity and exact packet prefixes are checked before using a range. Padding and changes in bitrate are counted frame by frame. A different sample clock, a broken stream or an unsupported provider falls back to the original packet walk. The sequential checkpoint decoder is unchanged.

### Live tests with a fresh transcript

An offline Android 16 x86_64 emulator had two cores and 1.93 GiB of RAM. A separate pressure helper held memory for up to 200 seconds and the reader received a critical memory trim. Each run opened a new library entry for the same private Italian Dune EPUB (201,665 words) and 20.5-hour MP3. MediaPlayer was playing and Whisper tiny Q5_1 was transcribing on one CPU thread. The optional compact tests also ran the 16 MB CavaAlign v1 int8 model with ONNX Runtime Android 1.32 on one CPU thread. The large Italian pack was absent. Tests ran in a separate release-mode probe that uses the app's reader and audio code. The emulator logged System UI timeouts at startup. Host load varied during builds.

For comparison only, an independent Italian wav2vec2 int8 model on the Windows i7-9750H host used ONNX Runtime CPU 1.31.1 with two threads to estimate word onsets from decoded audio. The reader never received these times. Errors below compare seek commands with those estimates. A player callback reports the audio clock, not the sound at the speaker. Neither verifies every word in the book.

The 0.6.8 compact run sent the one-hour and two-hour taps 386.318 and 646.822 seconds early. Neither was corrected. All 415 highlight changes appeared on the displayed page but zero had measured support. An on-page test alone would have missed the bug.

A development run with the new MP3 index and compact checks, before final rolling-window changes, gave these results. Earlier matches change the next estimate, so the order matters.

| Word ordinal | First error | Time until correction | Corrected error |
| --- | ---: | ---: | ---: |
| 14256 (reported passage) | −544.762 s | 42.257 s | −12 ms |
| 8753 | −43.825 s | 13.422 s | −52 ms |
| 18123 | −88.457 s | 27.488 s | −32 ms |

The first seek dispatched within 1 ms after the double tap was recognized. Android acknowledged it in 32–103 ms. During 235 seconds, 494/494 highlight changes were on page and 339 had strong timing. Median absolute error on 42 supported changes with references was 32 ms (p95 52 ms). Including provisional positions, the median over 100 observations rose to 11.379 seconds. The longest gap between highlight changes was 20.175 seconds, including time held on a selected word. App PSS peaked at 313 MiB and available memory fell to 294 MiB.

In the final standard-mode run the first tap on word 14256 dispatched in 1 ms and Android acknowledged it in 68 ms. Whisper found the earlier passage and queued a second clip near the requested location. It **did not verify the selected word before timeout**. Peak PSS was 227 MiB, minimum available memory 307 MiB. The sequential checkpoint reached just 12 seconds in 159 seconds of observation. This path can lag substantially on a slow device.

### Following playback without a selected word

In a separate low-memory run, both word corrections were confirmed on the next rendered frame following the Android seek acknowledgement. Word 14256 was 12 ms early after 49.807 seconds and word 8753 was 52 ms early after 21.568 seconds. A slider seek then moved audio to 7,180 seconds, with no tap on a word. The first page estimate was wrong. After 18.815 seconds a broad audio check moved the text from page 519 to 511 and playback continued through 515. A match for word 18123 was still estimated 1.069 seconds early as the player had already passed the end of the analyzed clip. Measured words returned after 36.820 seconds. Of 510 highlight changes across the run, all appeared on the expected page and 205 had strong timing. Available memory fell to 296 MiB and app PSS peaked at 308 MiB.

For that case, the next version of the rolling check placed its 24-second recovery window up to ten seconds ahead of the player. This only changes how the app looks for the passage during ordinary playback. An explicit word check stays centered on the target word. The same host model separately decoded five overlapping 18-second clips across the minute following the slider seek. Scoring uses each common word once and includes provisional words. There is no score when the highlight is too far away to overlap those reference words, so time to recover is reported separately.

| Metric after moving the slider | First rolling check | Forward window in 0.6.9 |
| --- | ---: | ---: |
| First word within two seconds of the reference passage | 18.815 s | 20.232 s |
| First strongly timed word in the passage | 36.820 s | 20.232 s |
| Common first visits within 100 ms of the reference | 42/111 | 81/111 |
| Median absolute onset error | 1,108 ms | 32 ms |
| 95th percentile | 1,972 ms | 872 ms |
| Worst common word | 2,221 ms | 1,134 ms |

The final run took slightly longer to get to the passage but arrived on a measured word. It followed pages 511 through 515 without seeking audio again. In the 65.7 seconds following the scrub, 120/187 observed changes had a reference. Among those, 88 had measured timing (median error 32 ms) and 32 remained estimates (median 677 ms). Early changes while still on the wrong page are absent from this paired timing score. The comparison covers one excerpt on one emulator.

The same run started with double taps on 14256 and 8753. The provisional times were 544.762 and 40.535 seconds early. The commands dispatched within 1 ms after recognition of the double tap, and the player acknowledged them in 89 and 23 ms. The two corrected commands arrived 53.274 and 17.589 seconds after the first pointer down. Both were confirmed on the intended page and the player reported the requested times of 5,725.340 and 3,601.060 seconds, 12 and 52 ms early by the independent estimate. All 515 observed highlight changes were attached to the displayed page. Only 265 were strongly timed. Peak PSS was 300 MiB, minimum available memory 292 MiB, and the sequential checkpoint reached 12 seconds during the 225-second run.

To reproduce the test with your own recording and onsets, follow the [live probe instructions](../tools/live_reader/README.md#tapping-a-word-in-an-unindexed-chapter). All 77 Flutter tests, Dart analysis, the synthetic Java MP3 index and CTC checks passed. Android accepted the signed 0.6.9 release APK over 0.6.8 on the same isolated emulator. The app opened in the foreground after dismissing the existing System UI timeout. The certificate is the same Android Debug certificate used by 0.6.8. The physical Xiaomi was unavailable.

## Flutter 0.6.8 alignment experiment

The standard timing path stays selected on upgrade. The optional [compact model](READER.md#optional-forced-alignment) costs RAM while active. Turning it off ignores its timing windows and leaves the existing transcript, Italian acoustic pack, positions and manual corrections in place.

All 68 Flutter tests passed. Dart analysis reported no issues and the Java synthetic alignment checks passed. An in-place installation of the release APK over 0.6.7 on the isolated Android 16 emulator opened the library. The emulator logged System UI and other system process timeouts at startup, before the comparison. The app had no recorded ANR. The on-device probe used pre-staged model weights. The downloader and hash check were tested separately on the host.

### Alignment method

The reader decodes 24 seconds around a target and runs one thread of CavaAlign v1 through ONNX Runtime. It processes 1.2 seconds at a time with 200 ms of context on each available side. Only the central frames contribute to a single word clock. It releases the session at the end of the window. A 24-second single inference was rejected after reader PSS reached 479 MiB and the pressure helper exited early. A second trial using 2-second steps kept the helper running and peaked at 311 MiB.

A local Viterbi search permits skipped letters and spoken introductions. The match needs a supported word onset, a majority of letters over the matched passage, six words and at least three distinctive longer words. The reader rejects repeated matches in the window. A partial result can move unconfirmed neighbors without granting them the solid highlight. An overlapping result cannot override stronger clocks. Accepted local results update only the affected range of the time index. Source text and positions are checked again on reload.

For audio seeks without a selected word or nearby evidence, the aligner can look up to 4,096 words on each side. It searches for unique sequences of seven letters in the unconstrained acoustic output. Six nonoverlapping fragments must agree on one region, with a majority greater than two thirds. The subsequent alignment needs at least 12 cues. If another seek intervenes or a confirmed anchor arrives, it discards the proposed relocation. Audio playback and the word seek command never wait for the model. The background worker yields between slices when the reader receives a touch.

### Live comparison

The test used the same local Italian Dune EPUB (201,665 words) and 20.5-hour MP3, opened by a release-mode Flutter probe with fresh IDs on every run. Playback used MediaPlayer on an isolated Android 16 x86_64 emulator with two cores and 1.93 GiB RAM. CPU Whisper tiny Q5_1 ran on one thread. The optional 356 MB Italian model was absent. The compact arm added CavaAlign v1 on one CPU thread. The emulator was offline during recognition. A separate disposable process reduced available memory and Android sent RUNNING_CRITICAL trim during playback.

The host matched observed words to the same sparse high-confidence Italian wav2vec2 timestamps used for 0.6.7. Those timestamps never entered the reader. A tap can alter the subsequent playback route. The paired comparison below counts each ordinal only on its first appearance in each run. These are agreements with another speech model, not human measurements of audible latency or a whole-book accuracy claim.

| Live metric | Standard 0.6.7 | 0.6.8 with alignment enabled |
| --- | ---: | ---: |
| Median absolute onset error, 120 shared words | 89 ms | 33 ms |
| 95th percentile on those words | 347 ms | 155 ms |
| Within 100 ms | 66/120 | 109/120 |
| Largest paired error | 689 ms | 689 ms |
| Word changes with the expected page visible | 277/277 | 287/287 |
| Word changes with strong timing evidence | 11 | 244 |
| Double taps that resumed on the requested ordinal | 6/6 | 6/6 |
| Second pointer release to seek dispatch | 0–1 ms | 0–1 ms |
| Second release to next Flutter frame | 4–22 ms | 4–43 ms |
| Android seek acknowledgement, median (range) | 43 ms (28–84) | 28 ms (25–95) |
| Absolute target error for five taps with reference times, median (max) | 155 ms (427) | 33 ms (155) |
| Reader PSS, median (peak) | 228 MiB (232) | 292 MiB (320) |
| Peak swap PSS | 29 MiB | 15 MiB |
| Lowest available system RAM | 319 MiB | 299 MiB |

A device bridge reconnection delayed the pressure helper in the second run until about 25 seconds into playback. Restricting both runs to first visits after 35 seconds leaves 97 common words under sustained pressure. Median error fell from 89 to 33 ms, p95 from 333 to 73 ms, and the number within 100 ms rose from 54 to 95. Under either method the slowest player callback and slowest UI frame after a tap were longer with alignment. A callback measures Android acknowledging the seek. Speaker output was not recorded.

Each run played for about 130 seconds and advanced the sequential Whisper checkpoint by 12 seconds alongside priority work. That first checkpoint took about 47 seconds from Play in the baseline and 55 seconds with alignment. The ten completed compact requests took a median 6.7 seconds each. One additional request was deferred for low memory and retried. In the aligned run the reader followed pages 6 and 8 through 16. The illustrated page 7 had no spoken word. Page consistency only measures whether the highlighted word is visible. It cannot establish that the right word was chosen.

### Distant seeks and earlier reader

On a second 140-second live run with a fresh transcript and alignment enabled, playback jumped to 3,580 then 7,180 seconds. The estimated page was initially wrong. An acoustic match returned after about 33 and 17 seconds respectively. The corrected passage appeared after about 34 and 19 seconds, moving from page 313 to 279 and 580 to 559. The two subsequent double taps were dispatched in 1 ms and acknowledged in 60 and 41 ms. One used an estimated word. Peak PSS was 314 MiB with available memory as low as 300 MiB. No claim of immediate recovery applies to an audio scrub into an unindexed chapter.

For comparison with the older Xiaomi 24091RPADG runs, a separate Windows i7-9750H replay used 24-second MP3 clips around the same hour marks, ONNX Runtime 1.32 CPU, CavaAlign v1 int8 on one thread and the Dart clock. Only the coarse book position was provided. The local search recovered 58 and 63 cues. At the archived reference midpoints the clock picked the expected ordinal 23/26 and 24/29 times. The earlier device with the 356 MB Italian model recorded 23/26 and 27/29. A diagnostic pass using a fresh Italian wav2vec2 CPU decode of the same clips found median clock shifts of 42 and 62 ms. Replacing only unambiguous corresponding reference timings within 300 ms gave 23/26 and 28/29. No offset was added to the app. The raw comparison is mixed and the devices and clocks differ.

**Decision.** Leave standard synchronization on by default. The opt-in model substantially improved the opening sample but used more memory, delayed the first sequential checkpoint and could still take several seconds to correct a distant seek. The live probe and scoring instructions are in [tools/live_reader](../tools/live_reader/README.md). Only synthetic test inputs are checked in.

## Flutter 0.6.7 pre-release

The [component inventory](MATERIAL_AUDIT.md) covers the Expressive migration and the places where the reader combines components. Android testing used the native Material wave in both player sizes. The contained loader is visual feedback only. A second tap can pause before the morph finishes. All 64 Flutter tests passed and Dart analysis was clean.

### Timing replay

Alessandria compares consecutive printed phrase boundaries with silences on the audio clock. It calculates the expected phrase duration using the existing word weights and elapsed speech with quiet intervals removed. A matching sequence needs two compatible breaks. The search considers at most 64 earlier candidates per point. After the opening, only bounded gaps between recognized cues are eligible. Timing inferred from a pause stays provisional. User timings and recognition retain their distinct priority.

A Windows Dart replay indexed all 201,665 words of the local Italian Dune EPUB. The reference consists of the same high-confidence wav2vec2 Italian CTC intervals as in 0.6.6. Rows below use absolute onset error. The first two use just the waveform pauses from the matching MP3, with no decoded words in the matcher.

| Available input | Reference onsets | 0.6.6 median | 0.6.7 median | 0.6.6 p95 | 0.6.7 p95 |
|---|---:|---:|---:|---:|---:|
| First 84 seconds of silences | 114 | 414 ms | 86 ms | 1,705 ms | 303 ms |
| First 164 seconds of silences | 214 | 735 ms | 90 ms | 3,587 ms | 821 ms |
| Two initial Whisper segments with priority clips, first 84 seconds | 114 | 181 ms | 127 ms | 1,117 ms | 843 ms |

The 164-second replay matched the exact printed word at 133 of 214 reference midpoints. The largest onset error in that interval was 1,511 ms. On the full 354-word reference set the saved Whisper, priority clip and repaired cases retained their 0.6.6 results of 206, 227 and 348 exact words respectively. The repaired case was within one word for all 354. The stored repairs overlap the reference. These results measure agreement with decoder output for one edition and recording. No independent human reference was available.

### Transcribing during playback

The first two fresh Android test runs exposed a failure that the archived material missed. In one 24-second priority clip, the first matched words tracked the recording and the last part drifted across several pauses. A double-tap correctly sought to the stored position of 63.719 s, while the reference onset was 60.073 s. The reader now uses an independent, bounded opening estimate to check for drift. After three agreeing words it requires three consecutive large errors in the same direction. It drops the unreliable timings from the active index, keeps the original clip intact and lets the affected words use estimated timing. Manual corrections and stronger sources retain priority.

Full-index replays of the two test jobs checked the same 102 model onsets from 42–94 s. The failing job's median error fell from 3,226 ms to 165 ms and p95 from 4,338 ms to 1,356 ms. The tapped word became an estimate at 60.029 s. The other job held at a 136 ms median and 1,217 ms p95. This check is limited to the independently sampled opening. Later passages still need sufficiently reliable decoded text or acoustic corrections.

The final run used an isolated two-core x86_64 Android 16 emulator with 1.93 GiB RAM. It opened the Italian Dune EPUB and corresponding 20.5-hour MP3 with fresh record IDs and no saved transcript, using MediaPlayer, CPU Whisper tiny Q5_1 on one thread and no optional acoustic model. A separate disposable process held memory while Android delivered RUNNING_CRITICAL trim during playback. The probe received no reference onsets until the logs were scored offline.

| Observation | Result |
|---|---|
| Time and recognition | 130.18 seconds of playback observation, 40 seconds decoded sequentially plus one priority clip |
| Highlight samples | 268 on the expected page, zero off page, 29 using recognized timing |
| Double-tap actions | All six reached the requested word and kept playing, including a recognized word |
| Response after the second release | Dispatch 0–4 ms, next Flutter frame 3–16 ms, Android seek acknowledgement 29–72 ms with a median of 51 ms |
| Timing on 205 samples with model references | Median absolute difference 106 ms, p95 728 ms, maximum 1,372 ms |
| Memory | Minimum available 301 MiB, reader PSS median 238 MiB and peak 243 MiB, maximum swap PSS 4 MiB |

Of the 205 samples with references, 178 were provisional and 27 used recognition. The median absolute differences were 98 ms and 131 ms respectively. The five double taps with references differed by 11–298 ms from the reference onset. The Android acknowledgement measures the seek callback. It cannot measure the first audible sample. The test traversed part of the opening and revisited a recognized page. A different clip location can give different results. Recognition still ran slower than playback. The measured median and peak PSS were 7 and 2 MiB higher respectively than the prior emulator run. These figures do not establish a memory saving or predict behavior on a physical low-end phone.

## Flutter 0.6.6 pre-release

The saved Italian Dune EPUB and MP3 provided a reproduction of word drift after extraction changes. All 255 cue offsets checked in the first 12 acoustic windows had moved by two characters. The reader now votes on displacement using distinct words, rejects competing matches and verifies the text of each moved word. The original annotation, transcript and repair records stay intact. The optional Italian decoder can also find a different passage using at least six ordered matches, a run of four and three distinctive words. It rejects repeated passages.

### Timing replay

A local Dart replay used the 201,665-word edition. The comparison selected 354 word intervals from the first 275 seconds of archived Italian wav2vec2 CTC output, using four-word phrases unique among the first 1,600 printed words and per-word confidence of at least 0.85. It checked the highlighted ordinal at each interval midpoint. The reference overlaps the saved acoustic repairs. These figures measure reconstruction against model output. They cannot establish accuracy against a person's hearing.

| Timing source | 0.6.5 exact | 0.6.6 exact | 0.6.6 within one word |
|---|---:|---:|---:|
| Saved Whisper segments | 195 | 206 | 335 |
| Segments with priority clips | 189 | 227 | 343 |
| Segments, clips, saved repairs and corrections | 188 | 348 | 354 |

Separate replay of the archived free decoder output recovered 342 of the same 354 intervals. This checks the matching code using a known decode. Live performance without that optional model is recorded below. A trial that used short pauses near commas for timing was discarded because it could propagate an error of several seconds.

### Fresh transcription and playback

The disposable Android 16 x86_64 emulator had two cores and 1.93 GiB RAM. It ran the release-mode Flutter probe with Android MediaPlayer, CPU Whisper tiny Q5_1 on one thread and the same Italian EPUB and 20.5-hour MP3. It used new IDs, no transcript or acoustic pack, a separate memory-pressure process and a RUNNING_CRITICAL trim during playback. Sparse reference onsets were joined to the logged ordinals on the host after playback.

| Observation | Result |
|---|---|
| Playback and recognition | 130.2 s of observation, 40 s decoded sequentially plus one priority clip |
| Highlight samples | 259 on the expected page, zero off page, 17 using recognized timing |
| Double taps during transcription | All 6 seeks acknowledged on the requested word, including one recognized word |
| Response after the second release | Dispatch 0–1 ms, next Flutter frame 10–33 ms, Android seek acknowledgement 35–116 ms |
| Timing against 197 reference samples | Median absolute difference 344 ms, 95th percentile 1,461 ms, maximum 2,570 ms |
| Memory | Minimum available 300 MiB, reader PSS median 231 MiB and peak 241 MiB, peak swap PSS 6 MiB |

Of the 197 observations with a reference, 182 were provisional and 15 were recognized. Median absolute differences were 344 ms and 313 ms respectively. The five taps with a reference differed by 11–1,053 ms from the reference onset. A fast seek only demonstrates that the player went to the timestamp requested. It does not ensure the timestamp is accurate or measure audible latency. Recognition was slower than playback. The probe covered part of the opening and revisited a recognized passage. Its results cannot establish behavior for an entire book or on the Xiaomi.

Flutter analysis and all 59 tests passed. The signed release APK installed over 0.6.5 (build 193) on the disposable emulator and launched as build 194. The signing certificate matches the previous build.

## Flutter 0.6.4 pre-release

The local Italian Dune EPUB contains nested block quotations with direct styled text and no paragraph element. The oldest paragraph-only reader missed 2,926 non-whitespace characters, including 84 of 737 candidate verse and italic passages. A failed bookmark migration could select this old parser again. The new reader matched all 1,057,792 non-whitespace source characters in spine order after excluding non-reading elements and image placeholders. All 365 legacy section starts mapped, as did a saved location beside the first song. Edits and ambiguous annotations still require an unambiguous match to change layouts.

Flutter rendered the title page with its illustration, chapter opening, quotation credit and six-line song locally. With the bundled Instrument Serif at 24 logical pixels, the 320 × 530, 218 × 408 and 145 × 234 text areas produced 40,238, 58,196 and 89,483 non-empty text boxes respectively. The checks found no vertical clipping, blank leaves or unexplained horizontal overflow. Character coverage is specific to this edition. New tests cover nested verse without paragraphs, paragraph indentation and spacing, centered titles, image offsets and tapping the printed words.

The live tests used a two-core x86_64 Android emulator with 1.93 GiB of RAM, Android MediaPlayer, CPU Whisper tiny Q5_1 with one recognition thread, and the matching 20.5-hour local MP3. Each run used a new ID with no transcript. A helper reserved up to 768 MiB and the app received a critical memory trim. The optional Italian acoustic pack was absent. Its corroboration guard was tested with synthetic cues.

An intermediate run under contention exposed a stale selection after the map of opening pauses arrived. The selected credit could shift the provisional timeline by over 20 seconds. The estimated seek is now released when the spoken chapter has started. A regression test preserves the initial tapped word and verifies recovery on the new clock. Comparisons against archived recognition are estimates, not hand-labeled onsets.

The final live run used the paragraph renderer and the corrected opening clock. The subsequent title-page centering and illustration sizing adjustments were checked separately with the local EPUB and Flutter widget tests. During 153.6 seconds of playback, the probe recorded the following results.

| Observation | Result |
|---|---|
| Highlight samples | 319 on the expected page, 0 off page, 15 using recognition |
| Double taps during transcription | 7 of 7 acknowledged on the requested word, including one recognized word |
| Dispatch after second release | 0–2 ms |
| First frame and Android acknowledgement | 17 ms and 65 ms median respectively, 128 ms maximum acknowledgement |
| Memory | 318 MiB minimum available, reader PSS median 230 MiB and peak 252 MiB |
| Continuous recognition | 12 s plus one priority clip, slower than playback |
| Comparison with archived speech windows | 400 ms median absolute difference on 232 matched samples, 2,288 ms maximum |

Across 88 words in common with the earlier 0.6.2/0.6.3 engine, median absolute difference fell from 673 to 489 ms. The previous run had lower median seek acknowledgement (30 ms) and more sequential transcription (40 s). Emulator load and available RAM varied. These short probes measure page attachment and seek handling, not speaker latency, perfect synchronization or sustained performance on a physical phone.

## Flutter 0.6.2 pre-release

The local live probe used the supplied Italian Dune EPUB and corresponding single MP3 (201,665 extracted words, about 20.5 hours of audio). Each run used a new book ID and started with no transcript. The Android x86_64 emulator had two cores and 1.93 GiB of RAM. Android MediaPlayer and CPU Whisper tiny Q5_1 ran together, with one inference thread. A separate low-memory helper reserved up to 768 MiB. No input files or raw device logs are distributed.

The initial inline-image change broke the opening detector by replacing whole-page illustrations with placeholders. That run was rejected. With the detector corrected, the provisional opening was at 18.62 s. The repeat ran for 130.2 s, including five seeks to estimated words and a review of a recognized word. The first 12 s of continuous transcription and one priority clip were available during playback. Recognition fell behind real time.

| Observation | Result |
|---|---|
| Highlight samples | 303 on the expected page, 0 off page, 21 using recognized timings |
| Seek dispatch after second release | 0–1 ms |
| Player acknowledgement | 6 of 6, median 61 ms, range 26–220 ms |
| RAM available to Android | Minimum 310 MiB |
| Reader PSS | Median 271 MiB, peak 286 MiB, peak swap PSS 117 MiB |
| Absolute clock difference on locally matched samples | Median 450 ms across 180 overlaps, maximum 4.38 s |

The comparison uses archived recognition windows with unique four-word matches. These are comparison points, not human-verified word onsets. Different runs visit different subsets. The previous 0.6.1 probe had a median 2.57 s difference across 324 overlaps and 293 MiB peak PSS. The rejected run under heavier host contention had 412 ms median acknowledgement and an 816 ms maximum. Do not extrapolate these short runs to physical speaker latency, an entire book or an older ARM phone.

The final run used the same emulator, book and backend after caching the pause map and holding automatic highlighting during its initial decode. During 130.2 s of playback and seeks it transcribed 40 s sequentially plus priority clips. All 253 sampled highlights stayed on the expected page. Only three of those samples used recognized timings. Six double taps took 0–1 ms to dispatch after the second release. Android acknowledged them in 8–56 ms with a median of 30 ms. The median absolute difference on 92 words shared with the 0.6.1 comparison improved from 1.699 s to 0.559 s. Available RAM fell to 301 MiB. Reader PSS reached 317 MiB with a median of 303 MiB. This run does not demonstrate lower peak RAM use or real-time recognition.

The 0.6.2 release APK was installed over 0.6.1 with the same signer on an empty test library. The Italian theme, language, storage and update pages were checked there. A separate local build of the updater with a lower version code detected 0.6.2 on GitHub and displayed Android's permission requirement. The 0.6.3 theme and navigation update keeps the 0.6.2 narration code.

## Reader 0.4.168 playback and progress

The Android 16 x86_64 emulator had two cores, 2,976 MiB RAM and a 192 MiB app heap growth limit. The bundled Whisper tiny Q5_1 CPU backend ran on one background thread. The test paired a 10,000-word synthetic filler text and two identical spoken passages with a 22-second, 16 kHz mono WAV. Windows speech synthesis generated the same 16 English words at 0 and 12 seconds.

Play resumed during transcription, including at 8.5 seconds in an untimed gap. The first 12 seconds showed 54.55% and completion showed 100%. The saved transcript contained all 32 words. Automatic passage matching declined the repeated text, so this fixture only checks playback, transcription and saved progress. The packaged build restored the paused 9.067441-second position after installation.

With the audio paused during inference, a sample of the emulator's WebView graphics and Android rendering threads showed 53% and 25% of a CPU core respectively. After stopping the transcription animation alone, three samples showed 0–9% and 0% respectively. The final build draws a progress ring without continuous animation. These short observations apply only to this emulator. Phone battery life and performance remain unmeasured.

The separate browser test in `reader/tests/linked-playback.mjs` uses known timings to check touch and mouse input, highlighted words, resume near the end of audio, sub-percent progress and a fast transcription pause/resume. `reader/tests/long-book.mjs` verified 6,000 timed words in a 100,000-word synthetic book with a 64 MiB Node old-space limit.

## Reader 0.4.166 performance checks

Compared with the 0.4.165 checkpoint `28fd530`. The Android tests used an isolated debug package on an Android 16 x86_64 emulator with two cores, 2,976 MiB RAM, a 192 MiB app heap growth limit and WebView 159. The physical Xiaomi did not accept the separate test install. The results below cover synthetic inputs.

| Test | 0.4.165 | 0.4.166 |
| --- | ---: | ---: |
| Median time from pointer release to the media `seeked` event, 10,000 words | 334 ms | 104 ms |
| Correct highlights at the end of the tap handler | 0/10 | 10/10 |
| Correct sampled highlights around word midpoints during playback | 23/23 | 20/20 |
| Retained phrase index for 100,000 distinct tokens, Node 24 | 9.31 MB | 1.10 MB |
| Largest retained decoded buffer across 11 stereo test clips, desktop Chromium | 30.98 MB | 6.14 MB |

The tap comparison used a 90-second silent WAV, 400 ms word intervals and ten simulated touches with the title bar hidden. Both builds sought once per visible word. The title bar intercepted one coordinate when the controls were open. The updated build's slowest seek was 499 ms. These are single runs with variable emulator load. The media event does not measure audible speech onset. Words without usable nearby timings can still need recognition before playback.

The updated 40,000-word run took 28.2 seconds to open and paginate 428 pages. All ten measured taps selected the correct word immediately. All 25 sampled playback highlights matched, an intentionally mismatched word received the estimated style, follow continued on the second page and the saved position matched playback. The original run reached its pagination timeout. The memory figures above describe individual data structures. They do not measure total app memory. All 11 rendered WAV clips matched the checkpoint byte for byte.

Run `node --test reader/tests/*.test.mjs` and `node --expose-gc --max-old-space-size=64 reader/tests/long-book.mjs`. The latter accepts an optional path to an earlier alignment module. After building the reader, run `reader/tests/linked-playback.mjs` and `reader/tests/playback-storage.mjs` with Node and the Playwright setup described in `reader/tests/shelf-visual.mjs`. The storage check covers reopen, edits, marks, annotations, failure rollback, reset and deletion.

On the same emulator, the bundled Whisper tiny Q5_1 CPU backend used one inference thread for a 6.12-second generated English WAV at 16 kHz. Both versions returned the same two sentences and the same 15 word intervals. Neither supplied individual timestamps for “A” and “to” in the second sentence. End-to-end transcription took 49.7 seconds before and 48.6 seconds after in single runs. This fixture checks transcription consistency. It does not establish a speedup or measure translation quality.

The existing shelf test differed from its 600 px reference by 1.56% on both versions. Comparing against temporary 0.4.165 captures passed the image check at all five widths. The subsequent horizontal-book travel assertion failed on both versions. The checked-in images and shelf interaction code are unchanged.

## Earlier linked reading checks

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

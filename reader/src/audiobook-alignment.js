const phraseLength = 4;

// Use the free decode, independently of the text supplied to the forced aligner.
// Several distinctive words must identify one ordered passage on the sample clock.
export function locateDecodedPassage(heard, align) {
  if (!heard?.length) return [];
  const confidence = new Map(heard.map(word => [word.start, word.confidence]));
  const matches = align([{words: heard.map(word => ({...word, text: word.word}))}])
    .filter(cue => !cue.estimated && confidence.get(cue.start) >= .8);
  if (matches.length < 6 || new Set(matches.filter(cue => cue.word.length >= 4).map(cue => cue.word)).size < 3) return [];
  if (matches.some((cue, i) => i && (cue.offset < matches[i-1].endOffset || cue.offset - matches[i-1].endOffset > 200))) return [];
  return matches.map(cue => ({...cue, confidence: confidence.get(cue.start), acousticRefined: true}));
}
const wordsPerSample = 34;

// An acoustic search may start inside a poorly timed gap. This time is only
// a probe location: it must never become a word timestamp without evidence.
export function narrationProbeCenter(clock, before, after, offset) {
  if (!before || !after || before.endOffset > offset || after.offset < offset ||
      !(after.start > before.end) || after.start - before.end > 600) return;
  const left = clock.unitsAt(before.endOffset), right = clock.unitsAt(after.offset);
  if (right > left) return before.end + (after.start - before.end) *
    (clock.unitsAt(offset) - left) / (right - left);
}
const maxSamples = 96;

export function tokens(text) {
  return Array.from(text.matchAll(/[\p{L}\p{N}][\p{L}\p{N}\p{M}]*/gu), match => ({
    word: match[0].normalize('NFKC').toLowerCase(),
    offset: match.index,
    endOffset: match.index + match[0].length,
  }));
}

const clockFeatures = new WeakMap();

function speechWeights(text, words, cues = [], cache = false) {
  const samples = new Map();
  let features = cache && clockFeatures.get(words);
  if (!features || features.text !== text) {
    const buckets = new Uint8Array(words.length);
    const defaults = new Float64Array(words.length);
    for (const [index, word] of words.entries()) {
      const spelling = word.word.normalize('NFD').replace(/\p{M}/gu, '');
      const letters = Array.from(spelling).length;
      const syllables = spelling.match(/[aeiouyαεηιουωаеёиоуыэюя]+/gu)?.length ?? Math.ceil(letters / 3);
      const trail = text.slice(word.endOffset, words[index + 1]?.offset);
      const paragraph = /\n\s*\n/.test(trail);
      const stop = /[.!?…]/u.test(trail);
      const comma = /[,;:]/u.test(trail);
      const pause = stop || trail.includes('\n') ? .65 : comma ? .28 : 0;
      buckets[index] = Math.min(12, word.word.length) * 4 + (paragraph ? 3 : stop ? 2 : comma ? 1 : 0);
      defaults[index] = .56 + Math.min(7, syllables) * .27 + Math.min(18, letters) * .045 + pause + (paragraph ? .9 : 0);
    }
    features = {text, buckets, defaults};
    if (cache) clockFeatures.set(words, features);
  }
  // Both lists are in script order. Walk them together without retaining
  // a separate offset-to-duration map for an entire audiobook.
  let wordIndex = 0;
  for (let i = 1; i < cues.length; i++) {
    const a = cues[i - 1], b = cues[i];
    const span = b.start - a.start;
    if (a.estimated || b.estimated || !(span > .06 && span < 4 && b.offset >= a.endOffset
      && b.offset - a.endOffset < 20) || /[\p{L}\p{N}]/u.test(text.slice(a.endOffset, b.offset))) continue;
    while (wordIndex < words.length && words[wordIndex].offset < a.offset) wordIndex++;
    if (words[wordIndex]?.offset !== a.offset) continue;
    const key = features.buckets[wordIndex];
    if (!samples.has(key)) samples.set(key, []);
    samples.get(key).push(span);
  }
  const medians = new Map();
  for (const [key, values] of samples) {
    if (values.length >= 5) medians.set(key, values.sort((a,b) => a-b)[values.length >> 1]);
  }
  const weights = new Float64Array(words.length + 1);
  for (let index=0; index<words.length; index++) {
    const learned = medians.get(features.buckets[index]);
    weights[index + 1] = weights[index] + (learned ? learned * 3.5 : features.defaults[index]);
  }
  return weights;
}

function intervalWords(interval) {
  // The common case is a single word with an explicit start and end.
  if (/^[\p{L}\p{N}][\p{L}\p{N}\p{M}]*$/u.test(interval.text)) {
    return [{word: interval.text.normalize('NFKC').toLowerCase(), offset: 0, endOffset: interval.text.length,
      start: interval.start, end: interval.end}];
  }
  const words = tokens(interval.text);
  if (words.length === 1) return [{...words[0], start:interval.start, end:interval.end}];
  const weights = speechWeights(interval.text, words);
  const span = interval.end - interval.start;
  const total = weights.at(-1);
  return words.map((word, index) => ({
    ...word, start: interval.start + span * weights[index] / total,
    end: interval.start + span * weights[index + 1] / total,
  }));
}

export function narrationClock(text, wordsPerMinute, cues, words = tokens(text)) {
  const weights = speechWeights(text, words, cues, true);
  const average = words.length ? weights.at(-1) / words.length : 1;
  function indexAt(values, value, get = item => item) {
    let low = 0;
    let high = values.length;
    while (low < high) {
      const mid = (low + high) >>> 1;
      if (get(values[mid]) <= value) low = mid + 1;
      else high = mid;
    }
    return Math.max(0, low - 1);
  }
  return {
    unitsAt(offset) {
      if (!words.length || offset <= words[0].offset) return 0;
      if (offset >= text.length) return weights.at(-1);
      const index = indexAt(words, offset, word => word.offset);
      const width = (words[index + 1]?.offset ?? text.length) - words[index].offset;
      return weights[index] + (weights[index + 1] - weights[index]) * (offset - words[index].offset) / width;
    },
    offsetAt(units) {
      if (!words.length || units <= 0) return 0;
      if (units >= weights.at(-1)) return text.length;
      const i = indexAt(weights, units);
      const fraction = (units - weights[i]) / (weights[i + 1] - weights[i]);
      return words[i].offset + ((words[i + 1]?.offset ?? text.length) - words[i].offset) * fraction;
    },
    wordAt(offset) { return words[indexAt(words, offset, word => word.offset)]; },
    unitsPerSecond: wordsPerMinute > 0 ? wordsPerMinute * average / 60 : undefined,
  };
}

// Merge overlapping silence measurements from independently decoded clips.
// Keeping intervals disjoint also makes a binary search by end time valid.
export function narrationPauses(windows) {
  const intervals = [];
  for (const window of windows) {
    const first = window.cues?.[0]?.start, last = window.cues?.at(-1)?.end;
    for (const [start, end] of window.pauses ?? []) {
      const a = Math.max(first, start), b = Math.min(last, end);
      if (b > a) intervals.push([a, b]);
    }
  }
  const result = [];
  for (const interval of intervals.sort((a, b) => a[0] - b[0])) {
    const previous = result.at(-1);
    if (previous && interval[0] <= previous[1]) previous[1] = Math.max(previous[1], interval[1]);
    else result.push(interval);
  }
  return result;
}

// Convert a gap in either direction using the same clock, so a word tap and
// the reading highlight agree even when neither has a measured timestamp.
export function estimateNarrationGap(clock, before, after, value, direction, pauses = [], softFollow = false) {
  const pace = clock.unitsPerSecond;
  const start = before?.end;
  const end = after?.start;
  const left = before ? clock.unitsAt(before.endOffset) : undefined;
  const right = after ? clock.unitsAt(after.offset) : undefined;
  const inRange = (x, a, b) => x >= a && x <= b;
  const byTime = direction === 'offset';
  const lo = byTime ? start : left;
  const hi = byTime ? end : right;
  if (before && after && end > start && right > left && inRange(value, lo, hi)) {
    const gaps = [];
    for (const [a, b] of pauses) {
      if (b <= start) continue;
      if (a >= end) break;
      const from = Math.max(start, a);
      const to = Math.min(end, b);
      const previous = gaps.at(-1);
      if (previous && from <= previous[1]) previous[1] = Math.max(previous[1], to);
      else if (to > from) gaps.push([from, to]);
    }
    const spokenElapsed = time => time - start - gaps.reduce((total, [a, b]) =>
      total + Math.max(0, Math.min(time, b) - a), 0);
    const spokenDuration = spokenElapsed(end);
    if (spokenDuration <= .05) return;
    const observed = (right - left) / spokenDuration;
    // Nearby confirmed words bound the error even when a short phrase
    // includes a pause or the narrator reads it unusually quickly.
    const shortGap = end - start <= 12 && right - left <= 36;
    const nearby = softFollow && end - start <= 45 && right - left <= 110;
    if (shortGap || nearby || (pace ? inRange(observed / pace, .5, 2) : inRange(observed, .08, 16))) {
      const fraction = byTime ? spokenElapsed(value) / spokenDuration : (value - lo) / (hi - lo);
      const initial = clock.rateAt?.(start) ?? observed;
      const final = clock.rateAt?.(end) ?? observed;
      // Use the nearby speaking rates as a bounded correction to the bridge.
      // Both directions use the same monotonic curve and fixed sample endpoints.
      const bend = shortGap ? 0 : Math.max(-.35, Math.min(.35, (initial - final) / (2 * observed)));
      const progress = x => x + bend * x * (1 - x);
      if (byTime) return clock.offsetAt(left + progress(fraction) * (right - left));
      let low = 0;
      let high = 1;
      for (let i = 0; i < 32; i++) {
        const middle = (low + high) / 2;
        if (progress(middle) < fraction) low = middle;
        else high = middle;
      }
      const elapsed = (low + high) / 2 * spokenDuration;
      let time = start + elapsed;
      for (const [a, b] of gaps) {
        if (time < a) break;
        time += b - a;
      }
      return Math.min(end, time);
    }
  }
  if (!pace) return;
  // Continue near a known word when a distant anchor conflicts with local
  // pace. Never extrapolate across the opposing anchor's text or audio.
  const limit = before && after ? 25 : 90;
  const options = [];
  for (const [time, units, sign] of [[start, left, 1], [end, right, -1]]) {
    if (!Number.isFinite(time) || !Number.isFinite(units)) continue;
    const delta = byTime ? value - time : (value - units) / pace;
    if (delta * sign < 0 || Math.abs(delta) > limit) continue;
    const estimatedTime = time + delta;
    const estimatedUnits = units + delta * pace;
    if ((before && (estimatedTime < start || estimatedUnits < left))
      || (after && (estimatedTime > end || estimatedUnits > right))) continue;
    options.push({ distance: Math.abs(delta), value: byTime ? clock.offsetAt(estimatedUnits) : estimatedTime });
  }
  return options.sort((a, b) => a.distance - b.distance)[0]?.value;
}

const phraseAt = (words, start) => words.slice(start, start + phraseLength).map(word => word.word).join(' ');

export function transcriptSeeker(text, transcript) {
  const book = tokens(text);
  const spoken = [];
  const positions = new Map();
  for (const segment of transcript ?? []) {
    const intervals = segment.words?.length ? segment.words : [segment];
    for (const interval of intervals) {
      const words = intervalWords(interval);
      words.forEach(({ word, start }) => {
        if (!positions.has(word)) positions.set(word, []);
        positions.get(word).push(spoken.length);
        spoken.push({ word, start, estimated: interval === segment || words.length !== 1 });
      });
    }
  }
  return (offset, currentTime, maxTimeError = Infinity) => {
    let low = 0;
    let high = book.length;
    while (low < high) {
      const middle = (low + high) >>> 1;
      if (book[middle].endOffset <= offset) low = middle + 1;
      else high = middle;
    }
    let best;
    for (let distance = 0; distance <= 8; distance++) {
      const neighbors = distance ? [low - distance, low + distance] : [low];
      for (const index of neighbors) {
        const candidates = positions.get(book[index]?.word) ?? [];
        for (const candidate of candidates) {
          if (Math.abs(spoken[candidate].start - currentTime) > maxTimeError) continue;
          let context = 0;
          for (let shift = -4; shift <= 4; shift++) {
            if (shift && book[index + shift]?.word && book[index + shift].word === spoken[candidate + shift]?.word) context++;
          }
          // A nearby word needs context so common words don't jump to another chapter.
          if (context < (distance ? 2 : 1) && (distance || candidates.length !== 1)) continue;
          const timeDistance = Math.abs(spoken[candidate].start - currentTime);
          const score = context * 3 - distance;
          if (!best || score > best.score || (score === best.score && timeDistance < best.timeDistance)) {
            best = { ...spoken[candidate], score, timeDistance, estimated: Boolean(distance || spoken[candidate].estimated) };
          }
        }
      }
    }
    return best;
  };
}

export function alignTimedWords(text, transcript, from = 0, to = text.length) {
  return createTimedWordAligner(text, from, to)(transcript);
}

export function createTimedWordAligner(text, from = 0, to = text.length, written = tokens(text.slice(from, to))) {
  // Keep only positions into the script, rather than a second copy of every
  // four-word phrase. A negative entry marks a repeated (ambiguous) phrase.
  let capacity = 8;
  while (capacity < written.length * 1.5) capacity *= 2;
  const index = new Int32Array(capacity);
  function slot(words, start) {
    let hash = 2166136261;
    for (let i = 0; i < phraseLength; i++) {
      const word = words[start + i].word;
      for (let j = 0; j < word.length; j++) hash = Math.imul(hash ^ word.charCodeAt(j), 16777619);
      hash = Math.imul(hash ^ 32, 16777619);
    }
    let key = hash & (capacity - 1);
    while (index[key]) {
      // Hash collisions must never create a timing match or hide a real one.
      const candidate = Math.abs(index[key]) - 1;
      let i = 0;
      while (i < phraseLength && written[candidate + i].word === words[start + i].word) i++;
      if (i === phraseLength) break;
      key = (key + 1) & (capacity - 1);
    }
    return key;
  }
  for (let i = 0; i + phraseLength <= written.length; i++) {
    const key = slot(written, i);
    index[key] = index[key] ? -Math.abs(index[key]) : i + 1;
  }
  const lookup = (words, start) => index[slot(words, start)] - 1;
  return transcript => alignTranscriptWords(written, lookup, transcript, from, text);
}

function alignTranscriptWords(written, lookup, transcript, from, text) {
  const spoken = [];
  for (const segment of transcript ?? []) {
    const intervals = segment.words?.length ? segment.words : [segment];
    for (const interval of intervals) {
      const words = intervalWords(interval);
      const estimated = interval === segment || words.length !== 1;
      const compound = interval !== segment && words.length > 1 && /^[\p{L}\p{N}]+(?:['’‐‑-][\p{L}\p{N}]+)+$/u.test(interval.text.trim())
        ? interval : undefined;
      for (const {word, start, end} of words) spoken.push({word, start, end, estimated, compound});
    }
  }
  const hits = [];
  for (let i = 0; i + phraseLength <= spoken.length; i++) {
    if (spoken[i + phraseLength - 1].start - spoken[i].start > 8) continue;
    const match = lookup(spoken, i);
    if (match >= 0) hits.push({ spoken: i, written: match });
  }
  const positions = new Map();
  const used = new Set();
  const result = [];
  function add(timed, word) {
    used.add(word.offset);
    const cue = {word: timed.word, offset: from + word.offset, endOffset: from + word.endOffset,
      start: timed.start, end: timed.end, estimated: timed.estimated};
    if (timed.compound) cue.compound = timed.compound;
    result.push(cue);
  }
  for (const [i, hit] of hits.entries()) {
    const supports = other => other && Math.abs(other.spoken - hit.spoken) <= 14 &&
      Math.abs(other.spoken - hit.spoken - other.written + hit.written) <= 2;
    if (!supports(hits[i - 1]) && !supports(hits[i + 1])) continue;
    for (let offset = 0; offset < phraseLength; offset++) {
      const word = written[hit.written + offset];
      if (used.has(word.offset)) continue;
      positions.set(hit.spoken + offset, hit.written + offset);
      add(spoken[hit.spoken + offset], word);
    }
  }
  // Recover individual timed words between confirming phrases, even when
  // recognition errors interrupt the exact phrase matches.
  let last;
  for (const [audio, book] of positions) {
    const n = last ? audio - last.audio - 1 : 0;
    const m = last ? book - last.book - 1 : 0;
    if (n > 0 && m > 0 && n <= 48 && m <= 48 && spoken[audio].start - spoken[last.audio].end <= 20) {
      // Align the script inside a confirmed phrase pair. Skipping either
      // sequence accommodates omitted ebook words and extra spoken words.
      const scores = Array.from({ length: n + 1 }, () => new Uint8Array(m + 1));
      for (let i = n - 1; i >= 0; i--) {
        for (let j = m - 1; j >= 0; j--) {
          scores[i][j] = spoken[last.audio + i + 1].word === written[last.book + j + 1].word
            ? 1 + scores[i + 1][j + 1] : Math.max(scores[i + 1][j], scores[i][j + 1]);
        }
      }
      // Each rank in a longest common subsequence represents one spoken word.
      // Confirm a pair only if every optimal alignment uses it at that rank.
      const choices = new Array(scores[0][0]);
      let prefix = new Uint8Array(m + 1);
      for (let i = 0; i < n; i++) {
        const next = new Uint8Array(m + 1);
        const timed = spoken[last.audio + i + 1];
        for (let j = 0; j < m; j++) {
          const word = written[last.book + j + 1];
          if (word.word === timed.word) {
            const rank = prefix[j];
            next[j + 1] = rank + 1;
            if (rank + 1 + scores[i + 1][j + 1] === choices.length)
              choices[rank] = choices[rank] === undefined ? {word, timed} : null;
          } else next[j + 1] = Math.max(prefix[j + 1], next[j]);
        }
        prefix = next;
      }
      for (const choice of choices) {
        if (!choice || used.has(choice.word.offset)) continue;
        add(choice.timed, choice.word);
      }
    }
    last = { audio, book };
  }
  // A clip can begin or end inside a sentence. Recover exact neighboring
  // words from the edge of a confirmed phrase without linking a new passage.
  const firstPosition = positions.entries().next().value;
  const lastPosition = last && [last.audio, last.book];
  for (const [edge, direction] of [[firstPosition, -1], [lastPosition, 1]]) {
    if (!edge) continue;
    const [audio, book] = edge;
    for (let distance = 1; distance <= 8; distance++) {
      const timed = spoken[audio + direction * distance];
      const word = written[book + direction * distance];
      if (!timed || !word || timed.word !== word.word || Math.abs(timed.start - spoken[audio].start) > 5) break;
      if (used.has(word.offset)) break;
      add(timed, word);
    }
  }
  const ordered = result.sort((a, b) => a.start - b.start);
  const merged = [];
  for (let i = 0; i < ordered.length;) {
    if (!ordered[i].compound) { merged.push(ordered[i++]); continue; }
    const {compound, ...first} = ordered[i++];
    const group = [first];
    while (ordered[i]?.compound === compound) {
      const {compound: ignored, ...next} = ordered[i++];
      group.push(next);
    }
    const last = group.at(-1);
    const spelling = text.slice(first.offset,last.endOffset).normalize('NFKC').toLowerCase();
    const canonical = word => word.normalize('NFKC').toLowerCase().replace(/[’]/gu, "'").replace(/[‐‑]/gu, '-');
    if (canonical(spelling) === canonical(compound.text.trim())
        && group.every((cue,j) => !j || cue.offset === group[j-1].endOffset + 1)) {
      merged.push({...first, endOffset:last.endOffset, word:spelling,
        start:compound.start, end:compound.end, estimated:false});
    } else merged.push(...group);
  }
  return merged;
}

export function assessAudioSample(align, transcript, previous, following) {
  const words = transcript.reduce((total, segment) => total + tokens(segment.text).length, 0);
  const cues = orderedCues(align(transcript));
  if (!words || cues.length < 5) return { score: 0 };
  const first = cues[0];
  const last = cues.at(-1);
  let score = Math.min(1, cues.length / words);
  if ((previous?.lastOffset !== undefined && first.offset < previous.lastOffset)
    || (following?.firstOffset !== undefined && last.offset > following.firstOffset)) score *= .25;
  return { score, firstOffset: first.offset, lastOffset: last.offset };
}

export function adaptiveSampling(duration, saved = [], requestedCoverage = 0, quick = false) {
  const windowSize = quick ? 24 : duration >= 3 * 3600 ? 90 : duration >= 900 ? 60 : 36;
  const windows = [...saved].sort((a, b) => a.start - b.start);
  const minimum = duration <= 180 ? duration : Math.max(Math.min(duration, windowSize * 3), duration * .065);
  const coverage = () => windows.reduce((total, window) => total + window.end - window.start, 0);
  function record(window) {
    windows.push(window);
    windows.sort((a, b) => a.start - b.start);
  }
  function next() {
    const covered = coverage();
    const quality = windows.length ? windows.reduce((sum, item) => sum + item.score, 0) / windows.length : 0;
    const target = Math.min(duration, Math.max(requestedCoverage, minimum, duration * (.065 + (1 - quality) * .065)));
    if (!quick && covered + .5 >= target) return;
    // Sample both ends early so missing chapters or a different edition become apparent.
    if (!windows.length) return { start: 0, end: Math.min(duration, windowSize) };
    if (windows.at(-1).end < duration - .5 && windows.length === 1) {
      return { start: Math.max(windows[0].end, duration - windowSize), end: duration };
    }
    const trusted = windows.filter(window => window.score >= .35 && Number.isFinite(window.firstOffset));
    const rates = trusted.slice(1).map((window, i) => (window.firstOffset - trusted[i].lastOffset)
      / (window.start - trusted[i].end)).filter(rate => rate > 2 && rate < 45).sort((a, b) => a - b);
    const typical = rates[rates.length >> 1];
    let best;
    for (let i = 0; i <= windows.length; i++) {
      const previous = windows[i - 1];
      const following = windows[i];
      const start = previous?.end ?? 0;
      const end = following?.start ?? duration;
      const size = end - start;
      if (size < Math.min(windowSize, 20) && duration > 180) continue;
      if (size <= .5) continue;
      const weak = Math.min(previous?.score ?? .65, following?.score ?? .65);
      // Recheck the gaps beside uncertain samples before making another wide jump.
      // Even high-scoring samples can leave a bad bridge if an edition
      // omits text or the earlier match landed in a repeated passage.
      const offsetSpan = following?.firstOffset - previous?.lastOffset;
      const rate = offsetSpan / size;
      const inconsistent = Number.isFinite(rate) && (rate <= 0 || rate > 45
        || (quick && typical && (rate < typical * .72 || rate > typical * 1.4)));
      const priority = size * (1 + (1 - weak) * 1.1 + (inconsistent ? 1 : 0));
      if (!best || priority > best.priority) best = { start, end, previous, following, priority };
    }
    if (!best) return;
    const size = Math.min(windowSize, best.end - best.start);
    const left = best.previous?.score ?? .65;
    const right = best.following?.score ?? .65;
    const fraction = Math.abs(left - right) < .25 ? .5 : left < right ? .32 : .68;
    const start = best.start + (best.end - best.start - size) * fraction;
    return { start, end: start + size, previous: best.previous, following: best.following };
  }
  return { next, record, coverage, minimum, windows, windowSize };
}

// Keep a coherent sequence if transcription matches a repeated phrase out of order.
export function orderedCues(items) {
  const byTime = [...items];
  if (byTime.every((cue, i) => !i || (byTime[i-1].start < cue.start && byTime[i-1].offset < cue.offset))) return byTime;
  byTime.sort((a, b) => a.start - b.start || b.offset - a.offset);
  const ends = [];
  const previous = [];
  for (const [index, cue] of byTime.entries()) {
    let low = 0;
    let high = ends.length;
    while (low < high) {
      const mid = (low + high) >>> 1;
      if (byTime[ends[mid]].offset < cue.offset) low = mid + 1;
      else high = mid;
    }
    previous[index] = ends[low - 1];
    if (ends[low] === undefined || byTime[ends[low]].offset > cue.offset) ends[low] = index;
  }
  const output = [];
  for (let index = ends.at(-1); index !== undefined; index = previous[index]) output.push(byTime[index]);
  return output.reverse();
}

// A sampled decoder may return the right passage from a different clock.
export function consistentWithNarration(cue, ordered, tolerance = 4) {
  let lo=0, hi=ordered.length;
  while (lo<hi) {
    const mid=(lo+hi)>>>1;
    if (ordered[mid].offset<cue.offset) lo=mid+1; else hi=mid;
  }
  // Require a phrase on the other clock. One badly timed ASR token must
  // not invalidate a locally measured word or an ordinary pause.
  const before=ordered[lo-3], after=ordered[lo+2];
  return !(before && cue.end<before.start-tolerance || after && cue.start>after.end+tolerance);
}

// Fill gaps only when both the narration clock and ebook order agree.
export function mergeTimingEvidence(anchors, candidates) {
  const compatible = [];
  for (const cue of candidates) {
    if (!(cue.end > cue.start && cue.endOffset > cue.offset && cue.start >= 0)) continue;
    let low = 0;
    let high = anchors.length;
    while (low < high) {
      const mid = (low + high) >>> 1;
      if (anchors[mid].offset < cue.offset) low = mid + 1;
      else high = mid;
    }
    const before = anchors[low - 1];
    const after = anchors[low];
    if ((before && before.endOffset > cue.offset) || (after && after.offset < cue.endOffset)) continue;
    const start = Math.max(cue.start, before?.end ?? 0);
    const end = Math.min(cue.end, after?.start ?? Infinity);
    if (start === cue.start && end === cue.end) {
      compatible.push(cue);
      continue;
    }
    // Independent recognizers quantize boundaries differently. Retain the
    // measured intersection only when most of the original word survives.
    if (start - cue.start > .08 || cue.end - end > .08 ||
        end - start < Math.max(.02, (cue.end - cue.start) * .65)) continue;
    compatible.push({ ...cue, start, end });
  }
  // Each candidate is already fenced by its two ordered anchors in both
  // dimensions. Only candidates in the same gap can conflict with each other.
  if (!compatible.length) return anchors;
  const additions = orderedCues(compatible);
  if (!anchors.length) return additions;
  const merged = new Array(anchors.length + additions.length);
  let a = 0, b = 0;
  while (a < anchors.length || b < additions.length) {
    merged[a + b] = b === additions.length || (a < anchors.length && anchors[a].offset < additions[b].offset)
      ? anchors[a++] : additions[b++];
  }
  return merged;
}

function spokenSamples(segments) {
  const samples = [];
  let pending = [];
  for (const segment of segments) {
    const wordTimes = Boolean(segment.words?.length);
    const source = wordTimes ? segment.words : [segment];
    for (const interval of source) {
      const words = intervalWords(interval);
      words.forEach(({ word, start, end }) => {
        if (pending.length && (pending.length === wordsPerSample || start - pending.at(-1).end > 8)) {
          samples.push(pending);
          pending = [];
        }
        pending.push({ word, start, end, measured: wordTimes && words.length === 1 });
      });
    }
  }
  if (pending.length) samples.push(pending);
  const eligible = samples.filter(sample => sample.length >= 12);
  if (eligible.length <= maxSamples) return eligible;
  return Array.from({ length: maxSamples }, (_, index) => eligible[Math.round(index * (eligible.length - 1) / (maxSamples - 1))]);
}

function findAnchors(sample, index) {
  const hits = [];
  for (let token = 0; token <= sample.length - phraseLength; token++) {
    const word = index.get(phraseAt(sample, token));
    if (word >= 0) hits.push({ token, word, shift: word - token });
  }
  let best = [];
  for (const hit of hits) {
    const nearby = hits.filter(other => Math.abs(hit.shift - other.shift) <= 2);
    if (nearby.length > best.length) best = nearby;
  }
  if (best.length < 4 || best.length * 2 <= hits.length) return;
  const covered = new Set();
  for (const hit of best) {
    for (let offset = 0; offset < phraseLength; offset++) covered.add(hit.token + offset);
  }
  const score = covered.size / sample.length;
  if (covered.size < 12 || score < .48) return;
  const first = best[0];
  const last = best.at(-1);
  const anchors = new Map();
  for (const hit of best) {
    for (let offset = 0; offset < phraseLength; offset++) {
      const word = hit.word + offset;
      const spoken = sample[hit.token + offset];
      if (spoken.measured && !anchors.has(word)) anchors.set(word, spoken);
    }
  }
  return { first: first.word, last: last.word + phraseLength, start: sample[first.token].start,
    end: sample[last.token + phraseLength - 1].end, score, anchors };
}

function orderedMatches(matches) {
  const chains = [];
  for (const [index, match] of matches.entries()) {
    let prior = [];
    for (let i = 0; i < index; i++) {
      if (matches[i].last <= match.first && matches[i].end <= match.start && chains[i].length > prior.length) prior = chains[i];
    }
    chains.push([...prior, match]);
  }
  return chains.reduce((best, chain) => chain.length > best.length ? chain : best, []);
}

export function matchAudiobook(text, transcript, duration) {
  const words = tokens(text);
  const samples = spokenSamples(transcript);
  const index = new Map();
  for (const sample of samples) {
    for (let token = 0; token <= sample.length - phraseLength; token++) index.set(phraseAt(sample, token), -1);
  }
  for (let word = 0; word <= words.length - phraseLength; word++) {
    const key = phraseAt(words, word);
    const seen = index.get(key);
    if (seen === undefined) continue;
    index.set(key, seen === -1 ? word : -2);
  }
  const local = samples.map(sample => findAnchors(sample, index)).filter(Boolean);
  const aligned = orderedMatches(local);
  const first = aligned[0];
  const last = aligned.at(-1);
  const audioDuration = duration > 0 ? duration : transcript.at(-1)?.end || 0;
  const minimumSpread = Math.min(75, Math.max(6, audioDuration * .3));
  if (aligned.length < 2 || aligned.length / local.length < .7 || last.end - first.start < minimumSpread) return null;

  const rates = aligned.map(match => (match.last - match.first) / (match.end - match.start)).sort((a, b) => a - b);
  const observedRate = rates[Math.floor(rates.length / 2)];
  const passages = [];
  function add(firstWord, lastWord, start, end, estimated, anchors) {
    for (let word = firstWord; word < lastWord; word += 72) {
      const stop = Math.min(lastWord, word + 72);
      const startTime = start + (end - start) * (word - firstWord) / (lastWord - firstWord);
      const endTime = start + (end - start) * (stop - firstWord) / (lastWord - firstWord);
      const offset = words[word].offset;
      const excerpt = text.slice(offset, words[stop]?.offset).trimEnd();
      const passage = { text: excerpt, offset, start: startTime, end: endTime, estimated };
      if (anchors) {
        const timings = [];
        for (let index = word; index < stop; index++) {
          const known = anchors.get(index);
          if (known) timings.push([words[index].offset - offset, known.start, known.end]);
        }
        if (timings.length) passage.anchors = timings;
      }
      passages.push(passage);
    }
  }
  for (let i = 0; i < aligned.length; i++) {
    const match = aligned[i];
    const prior = aligned[i - 1];
    if (prior && prior.last < match.first && prior.end < match.start) {
      const elapsed = match.start - prior.end;
      const gapRate = (match.first - prior.last) / elapsed;
      if (elapsed <= 3600 && gapRate >= observedRate * .6 && gapRate <= observedRate * 1.65) {
        add(prior.last, match.first, prior.end, match.start, true);
      }
    }
    add(match.first, match.last, match.start, match.end, false, match.anchors);
  }
  return { passages, matches: aligned.length, score: Math.round(100 * aligned.reduce((sum, match) => sum + match.score, 0) / aligned.length) };
}

// Timings outside measured words are estimates between nearby anchors. Length
// and punctuation give longer words and sentence endings more reading time.
export function timedPassageWords(passage) {
  if (typeof passage.text !== 'string' || !Number.isFinite(passage.start)
    || !Number.isFinite(passage.end) || passage.end <= passage.start) return [];
  const words = tokens(passage.text);
  const anchors = new Map((passage.anchors ?? []).map(([offset, start, end]) => [offset, { start, end }]));
  const prefixWeight = speechWeights(passage.text, words);

  let cursor = 0;
  let time = passage.start;
  function estimate(stop, end) {
    const weight = prefixWeight[stop] - prefixWeight[cursor];
    for (let i = cursor; i < stop; i++) {
      const point = index => time + (end - time) * (prefixWeight[index] - prefixWeight[cursor]) / weight;
      Object.assign(words[i], { start: point(i), end: point(i + 1), estimated: true });
    }
  }
  for (const [i, word] of words.entries()) {
    const known = anchors.get(word.offset);
    if (!known || !Number.isFinite(known.start) || !Number.isFinite(known.end)
      || known.start < time || known.end <= known.start || known.end > passage.end) continue;
    estimate(i, known.start);
    Object.assign(word, { start: known.start, end: known.end, estimated: false });
    cursor = i + 1;
    time = known.end;
  }
  estimate(words.length, passage.end);

  const readable = [];
  for (const timed of words) {
    const previous = readable.at(-1);
    if (previous && /^['’\-‐‑]$/u.test(passage.text.slice(previous.endOffset, timed.offset))) {
      previous.endOffset = timed.endOffset;
      previous.end = timed.end;
      previous.estimated ||= timed.estimated;
    } else {
      readable.push({
        offset: timed.offset, endOffset: timed.endOffset, start: timed.start, end: timed.end, estimated: timed.estimated,
      });
    }
  }
  return readable;
}

// The same script positions can expose a constant decoder seek offset.
// Require multiple distinct words and a tight cluster before shifting a probe.
export function calibrateWindow(cues, reference, maxShift = 12) {
  const anchors = new Map(reference.filter(cue => !cue.estimated).map(cue => [cue.offset, cue.start]));
  const distinct = new Map(cues.filter(cue => !cue.estimated && cue.endOffset - cue.offset >= 4
    && anchors.has(cue.offset)).map(cue => [cue.offset, anchors.get(cue.offset) - cue.start]));
  const offsets = [...distinct.values()]
    .filter(delta => Math.abs(delta) <= maxShift).sort((a, b) => a - b);
  if (offsets.length < 6) return 0;
  const median = offsets[offsets.length >> 1];
  const agreeing = offsets.filter(delta => Math.abs(delta - median) <= 1.15);
  return agreeing.length >= Math.max(6, offsets.length * .7) ? median : 0;
}
export function guideNarration(text, transcript, script = tokens(text)) {
  const heard = transcript.flatMap(segment => (segment.words?.length ? segment.words : [segment])
    .flatMap(interval => {
      const words = intervalWords(interval);
      return words.map(word => ({ ...word, estimated: interval === segment || words.length !== 1 }));
    }));
  if (heard.length < 8) return [];
  const seeds = new Map(heard.filter(word => word.word.length >= 5).map(word => [word.word, []]));
  for (const [i, word] of script.entries()) {
    const positions = seeds.get(word.word);
    if (positions && positions.length <= 24) positions.push(i);
  }
  const candidates = new Set();
  for (const [i, word] of heard.entries()) {
    const positions = seeds.get(word.word);
    if (!positions || positions.length > 24) continue;
    for (const position of positions) candidates.add(Math.max(0, Math.floor((position - i) / 12) * 12));
  }
  const matches = [];
  for (const candidate of candidates) {
    const start = Math.max(0, candidate - 18);
    const written = script.slice(start, candidate + heard.length + 36);
    const scores = Array.from({ length: heard.length + 1 }, () => new Int16Array(written.length + 1));
    let best = [0, 0, 0];
    for (let i = 1; i <= heard.length; i++) {
      for (let j = 1; j <= written.length; j++) {
        const similarity = heard[i - 1].word === written[j - 1].word ? (written[j - 1].word.length >= 5 ? 5 : 2) : -3;
        const score = Math.max(0, scores[i - 1][j - 1] + similarity, scores[i - 1][j] - 2, scores[i][j - 1] - 2);
        scores[i][j] = score;
        if (score > best[0]) best = [score, i, j];
      }
    }
    const [score] = best;
    let [, i, j] = best;
    const cues = [];
    while (i > 0 && j > 0 && scores[i][j] > 0) {
      const word = written[j - 1];
      const timed = heard[i - 1];
      const equal = timed.word === word.word;
      if (scores[i][j] === scores[i - 1][j - 1] + (equal ? (word.word.length >= 5 ? 5 : 2) : -3)) {
        if (equal) cues.push({ ...timed, offset: word.offset, endOffset: word.endOffset });
        i--; j--;
      } else if (scores[i][j] === scores[i - 1][j] - 2) i--;
      else j--;
    }
    if (cues.length >= Math.max(8, heard.length * .32) && cues.filter(cue => cue.word.length >= 5).length >= 5)
      matches.push({ score, cues: cues.reverse() });
  }
  matches.sort((a, b) => b.score - a.score);
  const best = matches[0];
  if (!best) return [];
  const rival = matches.find(match => Math.abs(match.cues[0].offset - best.cues[0].offset) > 160);
  return rival && rival.score >= best.score * .85 ? [] : best.cues;
}

// Look for a sparse section ahead of the listener. Word density is only
// evidence of coverage; the probe must still match the script independently.
export function narrationAhead(cues, position, duration, horizon = 90, lead = 10, eligible = () => true) {
  const size = 8;
  const end = Math.min(duration, position + horizon);
  let index = 0;
  let high = cues.length;
  while (index < high) {
    const mid = (index + high) >>> 1;
    if (cues[mid].start < position + lead) index = mid + 1;
    else high = mid;
  }
  for (let start = position + lead; start + size <= end; start += size) {
    let count = 0;
    while (index < cues.length && cues[index].start < start + size) {
      if (!cues[index].estimated && (cues[index].confidence ?? 1) >= .7) count++;
      index++;
    }
    const center = start + size / 2;
    if (count < 8 && eligible(center)) return center;
  }
}

export function verifyNarrationWindow(text, transcript, matched) {
  const first = matched[0];
  const last = matched.at(-1);
  if (!first || !last || matched.length < 12) return;
  const expected = tokens(text.slice(first.offset, last.endOffset)).map(token => token.word);
  const heard = transcript.flatMap(segment => (segment.words?.length ? segment.words : [segment])
    .flatMap(interval => intervalWords(interval)))
    .filter(word => {
      const middle = (word.start + word.end) / 2;
      return middle >= first.start && middle <= last.end;
    }).map(token => token.word);
  if (expected.length < 12 || heard.length < 12 || expected.length > 512 || heard.length > 512) return;
  let previous = Uint16Array.from({ length: heard.length + 1 }, (_, index) => index);
  let current = new Uint16Array(heard.length + 1);
  for (const [i, word] of expected.entries()) {
    current[0] = i + 1;
    for (const [j, spoken] of heard.entries()) {
      current[j + 1] = Math.min(previous[j + 1] + 1, current[j] + 1, previous[j] + Number(word !== spoken));
    }
    [current, previous] = [previous, current];
  }
  return { errorRate: previous[heard.length] / expected.length, words: expected.length };
}

// Probe overlapping 24-second windows across the amount of text being prepared.
export function nextPreparationProbe(position, duration, secondsOfText, attempts) {
  if (!(duration > position)) return;
  const horizon = Math.min(duration - position, Math.max(48, secondsOfText || 0) + 12);
  for (let offset = 6; offset < horizon + 6; offset += 12) {
    const center = Math.min(position + offset, duration - .01);
    if (center >= position && attempts.every(previous => Math.abs(previous - center) >= 6)) return center;
  }
}

export function preparationComplete(total, missing) {
  return total > 0 && missing === 0;
}

// Keep only a short history of real probes. A rejected request must not
// consume a buffer slot while the native worker is staging the audiobook.
export function narrationBuffer() {
  const recent = [];
  return {
    clear() { recent.length = 0; },
    attempts(now) {
      while (recent.length && recent[0].until <= now) recent.shift();
      return recent.map(item => item.center);
    },
    record(center, now) {
      recent.push({center, until:now + 45000});
      if (recent.length > 12) recent.shift();
    },
    next(position, duration, horizon, allowed) {
      if (!(duration > position)) return;
      const end = Math.min(duration, position + Math.max(12, Math.min(120, horizon)));
      for (let t = position; t < end; t += 12) {
        const center = Math.min(duration - .01, t + 6);
        if (center >= position && allowed(center)) return center;
      }
    },
  };
}

// Compare independent readings only inside a gap bounded by measured ebook
// neighbors. The acoustic decoder supplies the interval, never interpolation.
export function scoredNarrationVariants(reference, known, forced, acoustic, clips) {
  const tokens = [...reference.matchAll(/[\p{L}\p{N}]+(?:['’-][\p{L}\p{N}]+)*/gu)];
  const measured = new Map(known.map(c=>[c.offset,c]));
  const constrained = new Map(forced.map(c=>[c.offset,c]));
  const clean = value => value.normalize('NFD').toLowerCase().replace(/\p{M}|[^\p{L}\p{N}]/gu,'');
  const phones = value => clean(value).replace(/ph/g,'f').replace(/th/g,'t').replace(/ch|c(?=[aou])/g,'k')
    .replace(/qu/g,'kw').replace(/h/g,'').replace(/tz|zz/g,'z').replace(/(.)\1+/g,'$1');
  function similarity(a,b) {
    const x=phones(a), y=phones(b);
    if (!x || !y) return 0;
    let row = Array.from({length:y.length+1},(_,i)=>i);
    for (let i=1;i<=x.length;i++) {
      const next=[i];
      for (let j=1;j<=y.length;j++) next.push(Math.min(row[j]+1,next[j-1]+1,row[j-1]+Number(x[i-1]!==y[j-1])));
      row=next;
    }
    return 1-row[y.length]/Math.max(x.length,y.length);
  }
  const readings = clips.filter(c=>Number.isFinite(c.origin)).map(c=>
    (c.result?.segments ?? []).flatMap(s=>s.words ?? []).map(w=>({
      word:String(w.text ?? w.word ?? '').trim(),start:c.origin+w.start,end:c.origin+w.end,
    })));
  const variants=[];
  for (let i=1;i+1<tokens.length;i++) {
    const token=tokens[i];
    if (measured.has(token.index)) continue;
    const left=measured.get(tokens[i-1].index), right=measured.get(tokens[i+1].index);
    if (!left || !right || right.start<=left.end || right.start-left.end>4) continue;
    const path=constrained.get(token.index);
    if (path?.confidence>=.58 && path.end>path.start && path.start>=left.end-.06 && path.end<=right.start+.06) {
      // Short articles can disappear in the greedy decode. Require both a
      // transcript and a forced path that independently locate the same word.
      const corroborated=readings.some(words=>words.some((word,j)=>{
        if (clean(word.word)!==clean(token[0])) return false;
        const overlap=Math.min(path.end,word.end)-Math.max(path.start,word.start);
        if (overlap<.5*(path.end-path.start) || Math.abs(word.start-path.start)>.24) return false;
        return [[words[j-1],left,tokens[i-1]], [words[j+1],right,tokens[i+1]]].some(([w,c,t])=>
          w && similarity(w.word,t[0])>=.75 && Math.abs(w.start-c.start)<.55);
      }));
      if (corroborated) {
        variants.push({...path,offset:token.index,endOffset:token.index+token[0].length,spoken:token[0],
          confidence:.75+.2*path.confidence,scoredNarration:true});
        continue;
      }
    }
    let candidates=acoustic.filter(w=>w.start>=left.end-.08 && w.end<=right.start+.08 &&
      w.end>left.end && w.start<right.start && clean(w.word));
    if (!candidates.length) {
      // The decoder may have joined the printed word to either neighbor.
      // Split on measured label onsets and compare only the sound in the gap.
      candidates = acoustic.flatMap(w=>{
        if (w.end<=left.end || w.start>=right.start || w.onsets?.length!==w.word.length) return [];
        const first=w.onsets.findIndex(t=>t>=left.end-.02 && t<right.start-.01);
        if (first<0) return [];
        const next=w.onsets.findIndex((t,k)=>k>first && t>=right.start-.01);
        const stop=next<0 ? w.word.length : next;
        const word=w.word.slice(first,stop);
        return clean(word) ? [{word,start:w.onsets[first],end:Math.min(right.start,w.onsets[stop]??w.end),confidence:w.confidence}] : [];
      });
    }
    // A name can be joined to a neighbor in both decoders. Score just the
    // acoustic labels emitted inside the forced word and require independent
    // contextual support on both sides before accepting its measured time.
    if (path?.confidence>=.45 && path.end>path.start && path.start>=left.end-.10 && path.end<=right.start+.12) {
      const labels=acoustic.flatMap(w=>w.onsets?.length===w.word.length ?
        w.onsets.map((at,k)=>({at,char:w.word[k]})).filter(x=>x.at>=path.start-.025 && x.at<path.end+.005) : []);
      const decoded=labels.map(x=>x.char).join('');
      const written=similarity(decoded,token[0]);
      for (const heard of readings) {
        if (!decoded || written<.55) break;
        const contextSide=direction=>{
          for (let step=1;step<=4;step++) {
            const flank=tokens[i+direction*step], cue=flank && measured.get(flank.index);
            if (cue && heard.some(w=>Math.abs(w.start-cue.start)<.65 && similarity(w.word,flank[0])>=.7)) return true;
          }
          return false;
        };
        if (!contextSide(-1) || !contextSide(1)) continue;
        const nearby=heard.filter(w=>w.start<path.end+.3 && w.end>path.start-.55);
        let best;
        for (let j=0;j<nearby.length;j++) for (let n=1;n<=2 && j+n<=nearby.length;n++) {
          const group=nearby.slice(j,j+n),spoken=group.map(w=>w.word).join(' ').trim();
          if (group.at(-1).end<path.start-.32 || group[0].start>path.end+.15) continue;
          const x=phones(decoded),y=phones(spoken);
          let agreement=similarity(decoded,spoken);
          // Only compare a fragment of a merged Whisper word if a sizable
          // majority of that word is present in the acoustic labels.
          if (x.length>=4 && x.length>=y.length*.50 && y.length>x.length)
            for(let k=0;k+x.length<=y.length;k++) agreement=Math.max(agreement,similarity(x,y.slice(k,k+x.length))*.96);
          const exact=clean(spoken)===clean(token[0]);
          if (x.length<4 && !exact) continue;
          if (!exact && agreement<.68 && !(written>=.95 && similarity(token[0],spoken)>=.5)) continue;
          const acousticWord=acoustic.find(w=>w.confidence>=.75 && phones(w.word)===phones(token[0]) &&
            Math.abs(w.start-path.start)<.10 && Math.abs(w.end-path.end)<.10);
          const score=.36*Math.max(agreement,exact?1:0,acousticWord?.word && similarity(token[0],spoken)>=.5 ? .85 : 0)+.24*written+.22+.18*path.confidence;
          if (score>=.78 && (!best || score>best.confidence)) best={offset:token.index,endOffset:token.index+token[0].length,
            start:path.start,end:path.end,spoken,confidence:score,scoredNarration:true};
        }
        if (best) { variants.push(best); break; }
      }
      if (variants.at(-1)?.offset===token.index) continue;
    }
    if (candidates.length!==1) continue;
    const sound=candidates[0], start=Math.max(sound.start,left.end), end=Math.min(sound.end,right.start);
    const forcedWord=constrained.get(token.index);
    const forcedAgrees=forcedWord?.confidence>=.42 && Math.abs(forcedWord.start-start)<.32 && Math.abs(forcedWord.end-end)<.32;
    if (sound.confidence<.45 && !forcedAgrees) continue;
    let best;
    for (const heard of readings) {
      for (let j=0;j<heard.length;j++) {
        if (Math.abs(heard[j].start-start)>.6) continue;
        for (let count=1;count<=2 && j+count<=heard.length;count++) {
          const last=heard[j+count-1];
          if (Math.abs(last.end-end)>.6) continue;
          const spoken=heard.slice(j,j+count).map(w=>w.word).join(' ').replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/gu,'');
          const agreement=similarity(spoken,sound.word), written=similarity(token[0],sound.word);
          const previous=heard[j-1], next=heard[j+count];
          const flank = (neighbor, expected, at) => neighbor && Math.abs(neighbor.start-at)<.75 &&
            similarity(neighbor.word,expected)>=.7;
          const flanks=Number(Boolean(flank(previous,tokens[i-1][0],left.start)))+
            Number(Boolean(flank(next,tokens[i+1][0],right.start)));
          const overlap=Math.min(last.end,end)-Math.max(heard[j].start,start);
          const independentWord=clean(spoken).length>=4 && clean(spoken)===clean(sound.word) &&
            sound.confidence>=.85 && overlap>=.7*Math.min(end-start,last.end-heard[j].start);
          const recognizesPrint=forcedAgrees && flanks>0 && written>=.6 && clean(spoken)===clean(token[0]) &&
            overlap>=.5*Math.min(end-start,last.end-heard[j].start);
          if (agreement<.65 || (!flanks && !forcedAgrees && !independentWord) ||
              (agreement<.999 && (!forcedAgrees || written<.6))) continue;
          const timing=1-Math.min(1,(Math.abs(heard[j].start-start)+Math.abs(last.end-end))/1.2);
          const context=Math.max(flanks/2, independentWord ? .5 : 0);
          const score=.5*(recognizesPrint ? 1 : agreement)+.2*timing+.15*context+.15*(forcedAgrees || independentWord || written>=.9 ? 1 : context);
          if (score>=.78 && (!best || score>best.confidence))
            best={offset:token.index,endOffset:token.index+token[0].length,start,end,spoken,confidence:score,scoredNarration:true};
        }
      }
    }
    if (best) variants.push(best);
  }
  return variants;
}

export function verifyItalianReadings(reference, cues, heard) {
  if (!heard?.length || !cues.length) return cues;
  const words = [...reference.matchAll(/[\p{L}\p{N}]+(?:['’-][\p{L}\p{N}]+)*/gu)];
  const readings = new Map(cues.map(cue => [cue.offset, cue]));
  const plain = word => word.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '');
  for (let i = 1; i + 1 < words.length; i++) {
    const target = words[i], previous = words[i-1], next = words[i+1];
    if (readings.get(target.index)?.confidence >= .7) continue;
    const left = readings.get(previous.index), right = readings.get(next.index);
    if (!(left?.confidence >= .85 && right?.confidence >= .85)) continue;
    const written = plain(target[0]);
    const euphonic = /^(ad|ed|od)$/.test(written) && /^[aeiou]/.test(plain(next[0]));
    // Italian transcriptions of foreign names often use Italian letter groups.
    const nameKey = word => plain(word).replace(/ch|c(?=[aou])/gu,'k').replace(/qu/gu,'kw')
      .replace(/ph/gu,'f').replace(/th/gu,'t').replace(/h/gu,'').replace(/tz/gu,'z');
    const isName = /^\p{Lu}/u.test(target[0]) && written.length >= 5;
    let found = heard.find((h,j) => j > 0 && j+1 < heard.length && h.confidence >= .85 &&
      (plain(h.word) === written || (euphonic && plain(h.word) === written[0]) ||
        (isName && nameKey(h.word) === nameKey(written))) &&
      plain(heard[j-1].word) === plain(previous[0]) && plain(heard[j+1].word) === plain(next[0]) &&
      Math.abs(heard[j-1].start-left.start) < .3 && Math.abs(heard[j+1].start-right.start) < .3 &&
      h.start >= left.end && h.end <= right.start && h.end > h.start);
    if (!found) {
      const prefix = plain(previous[0]);
      const joined = heard.find((h,j) => h.confidence >= .85 && plain(h.word) === prefix+written &&
        h.onsets?.length === h.word.length && Math.abs(h.start-left.start)<.2 &&
        h.onsets[prefix.length]>=left.end-.08 && h.end<=right.start && heard[j+1] &&
        plain(heard[j+1].word)===plain(next[0]) && Math.abs(heard[j+1].start-right.start)<.2);
      if (joined) {
        const start = Math.max(left.end, joined.onsets[prefix.length]);
        if (joined.end > start) found = {...joined, start};
      }
    }
    if (found) readings.set(target.index, {offset:target.index,endOffset:target.index+target[0].length,
      start:found.start,end:found.end,confidence:found.confidence});
  }
  return [...readings.values()].sort((a,b) => a.offset-b.offset);
}

export function verifiedOmissions(reference, anchors, acoustic, clips) {
  const words = [...reference.matchAll(/[\p{L}\p{N}]+(?:['’-][\p{L}\p{N}]+)*/gu)];
  const byOffset = new Map(anchors.map(c => [c.offset, c]));
  const normalized = w => w.normalize('NFC').toLowerCase().replace(/[^\p{L}\p{N}]/gu,'');
  const omissions = [];
  for (let i = 1; i+1 < words.length; i++) {
    const [previous, target, next] = words.slice(i-1,i+2);
    if (byOffset.has(target.index)) continue;
    const left = byOffset.get(previous.index), right = byOffset.get(next.index);
    if (!left || !right || right.start-left.end > .8 || right.start < left.end-.08) continue;
    const a = normalized(previous[0]), b = normalized(next[0]), wanted = normalized(target[0]);
    function skips(sequence, tolerance, greedy) {
      return sequence.some((h,j) => {
        const n = sequence[j+1];
        if (!n || Math.abs(h.end-left.end)>tolerance || Math.abs(n.start-right.start)>tolerance ||
            n.start-h.end > .8 || (greedy && (h.confidence<.85 || n.confidence<.85))) return false;
        const p = normalized(h.word), q = normalized(n.word);
        const prefix = i>=2 && p === normalized(words[i-2][0])+a;
        return (p===a || prefix) && q===b;
      });
    }
    if (!skips(acoustic,.24,true)) continue;
    let agrees = false, contradicts = false;
    for (const clip of clips) {
      if (!Number.isFinite(clip.origin)) continue;
      const heard = (clip.result?.segments ?? []).flatMap(s=>s.words ?? []).map(w=>({
        word:String(w.text ?? w.word ?? ''), start:clip.origin+w.start, end:clip.origin+w.end,
      }));
      if (heard.some(w=>normalized(w.word)===wanted && w.start>=left.end-.12 && w.end<=right.start+.12)) contradicts=true;
      if (skips(heard,.5,false)) agrees=true;
    }
    if (agrees && !contradicts) omissions.push({offset:target.index,endOffset:target.index+target[0].length,
      word:target[0],leftEnd:left.end,rightStart:right.start});
  }
  return omissions;
}

// Combine a measured CTC interval with an independent Whisper reading of the
// same audio. Require agreement on both flanks before accepting the middle.
export function corroborateAcousticWords(windows, clips) {
  const spelling = word => word.normalize('NFC').toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
  const sameReading = (written, b) => {
    let a = spelling(written);
    if (a === b) return true;
    if (!/['’-]/u.test(written) || Math.min(a.length,b.length) < 6) return false;
    const single = word => word.replace(/([^aeiou])\1/gu, '$1');
    a = single(a);
    b = single(b);
    if (a.length !== b.length || a[0] !== b[0] || a.at(-1) !== b.at(-1)) return false;
    const differences = [...a].filter((letter, i) => letter !== b[i]);
    if (differences.length > 1) return false;
    const voicing = word => word.replace(/d/gu,'t').replace(/b/gu,'p').replace(/g/gu,'k');
    return a.replace(/[aeiou]/gu, '') === b.replace(/[aeiou]/gu, '') || voicing(a) === voicing(b);
  };
  const nearby = (start, end, cue) => Math.abs(start + end - cue.start - cue.end) <= 1.1 &&
    Math.max(start, cue.start) - Math.min(end, cue.end) <= .15;
  function flank(heard, j, direction, cue) {
    const word = spelling(cue.word);
    const first = heard[j + direction];
    const second = heard[j + 2 * direction];
    if (!first) return false;
    if (first.word === word) return nearby(first.start, first.end, cue);
    if (!second) return false;
    const pair = direction < 0 ? [second, first] : [first, second];
    return pair[0].word + pair[1].word === word && nearby(pair[0].start, pair[1].end, cue);
  }
  const confirmed = new Map();
  for (const clip of clips) {
    if (!Number.isFinite(clip.origin)) continue;
    const heard = (clip.result?.segments ?? []).flatMap(s => s.words ?? []).map(w => ({
      word: spelling(String(w.text ?? w.word ?? '')), start: clip.origin + w.start, end: clip.origin + w.end,
    }));
    for (const {cues} of windows) {
      if (!heard.length || !cues.length || cues[0].start > heard.at(-1).end || cues.at(-1).end < heard[0].start) continue;
      for (let i = 1; i + 1 < cues.length; i++) {
        const [left, word, right] = cues.slice(i - 1, i + 2);
        if (word.confidence < .42 || word.confidence >= .7 || left.confidence < .85 || right.confidence < .85) continue;
        const match = heard.findIndex((h, j) => j > 0 && j + 1 < heard.length &&
          Math.abs(h.start - word.start) <= .55 && Math.abs(h.end - word.end) <= .55 &&
          sameReading(word.word, h.word) &&
          flank(heard, j, -1, left) && flank(heard, j, 1, right));
        if (match >= 0) confirmed.set(word.offset, {...word, corroborated: true});
      }
    }
  }
  return [...confirmed.values()];
}

// Older readers saved taps on individual parts of a hyphenated or elided
// word. A partial-word tap must not displace measured speech from other words.
export function compatibleWordCorrection(text, cue, acoustic) {
  if (!/^['’-][\p{L}\p{N}]/u.test(text.slice(cue.endOffset, cue.endOffset + 3)) &&
      !/[\p{L}\p{N}]['’-]$/u.test(text.slice(Math.max(0, cue.offset - 3), cue.offset))) return true;
  return !acoustic.some(other => other.confidence >= .9 &&
    (other.endOffset <= cue.offset || other.offset >= cue.endOffset) &&
    other.start < cue.end && other.end > cue.start);
}

// Choose a 24-second probe with the most outstanding words on the earliest
// repairable page. Waited-on or previously tried centers can still contribute
// words to a neighboring probe.
export function choosePreparationProbe(words, attempts, earliest) {
  const ordered = words.filter(word => Number.isFinite(word.center)).sort((a,b) => a.center - b.center);
  let best, bestCount = 0, left = 0, right = 0;
  for (const word of ordered) {
    while (left < ordered.length && ordered[left].center < word.center - 12) left++;
    while (right < ordered.length && ordered[right].center <= word.center + 12) right++;
    if (word.center < earliest || attempts.some(previous => Math.abs(previous - word.center) < 6)) continue;
    const count = right - left;
    if (!best || word.page < best.page || (word.page === best.page && count > bestCount)) {
      best = word;
      bestCount = count;
    }
  }
  return best;
}

// Preserve measured exact runs when other speech in a clip differs from the edition.
export function exactNarrationRuns(text, cues, segments, singleWords) {
  const at = new Map();
  let index = 0, ordinal = 0;
  for (const segment of segments) for (const interval of segment.words ?? []) {
    const words = intervalWords(interval);
    for (const word of words) {
      const entry = {word: word.word, index: index++, ordinal};
      at.set(word.start, entry);
      if (words.length === 1) singleWords?.set(interval.start, entry);
    }
    // Punctuation-only tokens still interrupt a sequential word pair.
    ordinal += Math.max(1, words.length);
  }
  const output = [];
  let run = [];
  function finish() {
    if (run.length >= 6 && run.filter(cue => cue.word.length >= 4).length >= 2) {
      for (const cue of run) output.push(cue);
    }
    run = [];
  }
  for (const cue of cues) {
    const previous = run.at(-1);
    const match = at.get(cue.start);
    if (cue.estimated || !match || match.word !== cue.word) { finish(); continue; }
    if (previous && (match.index !== at.get(previous.start).index + 1 || cue.start - previous.end > 2 ||
      /[\p{L}\p{N}]/u.test(text.slice(previous.endOffset, cue.offset)))) finish();
    run.push(cue);
  }
  finish();
  return output;
}

// The sequential decoder gives a single ordered clock. Inside a passage
// located by the phrase aligner, retain consecutive measured word pairs
// separated from a longer exact run by a recognition error.
export function sequentialNarrationWords(text, matched, segments) {
  const heard = new Map();
  const strong = exactNarrationRuns(text, matched, segments, heard);
  const pairs = [];
  for (let i=1; i<matched.length; i++) {
    const left=matched[i-1], right=matched[i];
    if (left.estimated || right.estimated || right.start-left.end>1.5 ||
        right.offset<left.endOffset || /[\p{L}\p{N}]/u.test(text.slice(left.endOffset,right.offset))) continue;
    const a=heard.get(left.start), b=heard.get(right.start);
    if (a?.word===left.word && b?.word===right.word && b.ordinal===a.ordinal+1 &&
        Math.max(left.word.length,right.word.length)>=4) pairs.push(left,right);
  }
  return mergeTimingEvidence(strong, pairs.filter((cue,i)=>cue!==pairs[i-1]));
}

// Place a free acoustic decode inside the printed passage using independent
// time anchors. Repeated short words require consistent order on both sides.
export function acousticPassage(words, heard, known) {
  if (!words.length || !heard.length) return [];
  const key = value => value.normalize('NFKC').toLowerCase().replaceAll('’', "'");
  const written = words.map(w => key(w.word));
  const sounds = heard.map(w => key(w.word));
  const byOffset = new Map(known.map(c => [c.offset,c]));
  const anchors = [];
  for (let i=0; i<words.length; i++) {
    const old=byOffset.get(words[i].offset);
    if (!old || written[i].length<3) continue;
    const matches=[];
    for (let j=0; j<heard.length; j++) {
      if (written[i]===sounds[j] && heard[j].confidence>=.85 && Math.abs(heard[j].start-old.start)<1) matches.push(j);
    }
    if (matches.length===1 && (!anchors.length || matches[0]>anchors.at(-1).j)) anchors.push({i,j:matches[0]});
  }
  if (anchors.length<3) return [];
  const pairs=new Map();
  const split=[];
  function accept(i,j) {
    if (written[i]===sounds[j] && heard[j].confidence>=.75) pairs.set(i,j);
  }
  for (const {i,j} of anchors) accept(i,j);
  for (let a=1;a<anchors.length;a++) {
    const left=anchors[a-1], right=anchors[a];
    if (heard[right.j].start-heard[left.j].end>8) continue;
    let i=left.i+1, j=left.j+1;
    while (i<right.i && j<right.j && written[i]===sounds[j]) accept(i++,j++);
    let k=right.i-1, n=right.j-1;
    while (k>=i && n>=j && written[k]===sounds[n]) accept(k--,n--);
    // A free decode may join consecutive printed words. Only split an
    // exact spelling, using the measured label onset at each real boundary.
    while (i<=k && j<=n) {
      const sound=heard[j];
      let stop=i, spelling=written[i];
      while (stop<k && spelling.length<sounds[j].length) spelling+=written[++stop];
      if (spelling!==sounds[j]) break;
      if (stop===i) accept(i,j);
      else if (sound.confidence>=.85 && sound.onsets?.length===spelling.length) {
        let cursor=0;
        for (let pos=i;pos<=stop;pos++) {
          const start=sound.onsets[cursor];
          cursor+=written[pos].length;
          const end=sound.onsets[cursor]??sound.end;
          if (start>=sound.start-.025 && end>start && end<=sound.end+.025)
            split.push({...words[pos],start,end,confidence:sound.confidence,acousticRefined:true});
        }
      }
      i=stop+1;
      j++;
    }
  }
  return [...pairs].sort((a,b)=>a[0]-b[0]).map(([i,j])=>({
    offset:words[i].offset,endOffset:words[i].endOffset,word:words[i].word,start:heard[j].start,
    end:heard[j].end,confidence:heard[j].confidence,acousticRefined:true
  })).concat(split).sort((a,b)=>a.offset-b.offset);
}

// CTC marks the first emitted label. For a brief word its attack can fall
// between label frames. Center the transition in this uncertainty interval,
// bounded by the previous measured sound and a single short syllable.
export function shortWordAttack(previous, next) {
  if (!next?.acousticRefined || !(next.confidence >= .85) ||
      next.end - next.start > .16 || next.end <= next.start) return next?.start;
  return Math.min(next.start, Math.max(previous?.end ?? 0,
    next.start - Math.min(.04, (next.end - next.start) / 2)));
}

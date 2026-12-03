const phraseLength = 4;
const wordsPerSample = 34;
const maxSamples = 96;

function tokens(text) {
  return Array.from(text.matchAll(/[\p{L}\p{N}][\p{L}\p{N}\p{M}]*/gu), match => ({
    word: match[0].normalize('NFKC').toLowerCase(),
    offset: match.index,
    endOffset: match.index + match[0].length,
  }));
}

function speechWeights(text, words, cues = []) {
  const durations = new Map();
  const samples = new Map();
  for (let i = 1; i < cues.length; i++) {
    const a = cues[i - 1], b = cues[i];
    const span = b.start - a.start;
    if (!a.estimated && !b.estimated && span > .06 && span < 4 && b.offset >= a.endOffset
      && b.offset - a.endOffset < 20 && !/[\p{L}\p{N}]/u.test(text.slice(a.endOffset, b.offset))) durations.set(a.offset, span);
  }
  const bucket = (word, trail) => Math.min(12, word.word.length) + '/' + (/\n\s*\n/.test(trail) ? 3 : /[.!?…]/.test(trail) ? 2 : /[,;:]/.test(trail) ? 1 : 0);
  for (const [i, word] of words.entries()) {
    if (!durations.has(word.offset)) continue;
    const key = bucket(word, text.slice(word.endOffset, words[i + 1]?.offset));
    if (!samples.has(key)) samples.set(key, []);
    samples.get(key).push(durations.get(word.offset));
  }
  const medians = new Map();
  for (const [key, values] of samples) {
    if (values.length >= 5) medians.set(key, values.sort((a,b) => a-b)[values.length >> 1]);
  }
  const weights = [0];
  for (const [index, word] of words.entries()) {
    const spelling = word.word.normalize('NFD').replace(/\p{M}/gu, '');
    const letters = Array.from(spelling).length;
    const vowelGroups = spelling.match(/[aeiouyαεηιουωаеёиоуыэюя]+/gu)?.length;
    const syllables = vowelGroups ?? Math.ceil(letters / 3);
    const trail = text.slice(word.endOffset, words[index + 1]?.offset);
    const pause = /[.!?…]|\n/u.test(trail) ? .65 : /[,;:]/u.test(trail) ? .28 : 0;
    const learned = medians.get(bucket(word, trail));
    weights.push(weights[index] + (learned ? learned * 3.5 : .56 + Math.min(7, syllables) * .27 + Math.min(18, letters) * .045 + pause + (/\n\s*\n/.test(trail) ? .9 : 0)));
  }
  return weights;
}

function intervalWords(interval) {
  const words = tokens(interval.text);
  const weights = speechWeights(interval.text, words);
  const span = interval.end - interval.start;
  const total = weights.at(-1);
  return words.map((word, index) => ({
    ...word, start: interval.start + span * weights[index] / total,
    end: interval.start + span * weights[index + 1] / total,
  }));
}

export function narrationClock(text, wordsPerMinute, cues) {
  const words = tokens(text);
  const weights = speechWeights(text, words, cues);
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

// Convert a gap in either direction using the same clock, so a word tap and
// the reading highlight agree even when neither has a measured timestamp.
export function estimateNarrationGap(clock, before, after, value, direction, pauses = []) {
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
    if (shortGap || (pace ? inRange(observed / pace, .5, 2) : inRange(observed, .08, 16))) {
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

export function createTimedWordAligner(text, from = 0, to = text.length) {
  const written = tokens(text.slice(from, to));
  const index = new Map();
  for (let i = 0; i + phraseLength <= written.length; i++) {
    const key = phraseAt(written, i);
    index.set(key, index.has(key) ? -1 : i);
  }
  return transcript => alignTranscriptWords(written, index, transcript, from);
}

function alignTranscriptWords(written, index, transcript, from) {
  const spoken = [];
  for (const segment of transcript ?? []) {
    const intervals = segment.words?.length ? segment.words : [segment];
    for (const interval of intervals) {
      const words = intervalWords(interval);
      words.forEach(word => spoken.push({
        ...word,
        estimated: interval === segment || words.length !== 1,
      }));
    }
  }
  const hits = [];
  for (let i = 0; i + phraseLength <= spoken.length; i++) {
    if (spoken[i + phraseLength - 1].start - spoken[i].start > 8) continue;
    const match = index.get(phraseAt(spoken, i));
    if (match >= 0) hits.push({ spoken: i, written: match });
  }
  const positions = new Map();
  const used = new Set();
  const result = [];
  for (const [i, hit] of hits.entries()) {
    const supports = other => other && Math.abs(other.spoken - hit.spoken) <= 14 &&
      Math.abs(other.spoken - hit.spoken - other.written + hit.written) <= 2;
    if (!supports(hits[i - 1]) && !supports(hits[i + 1])) continue;
    for (let offset = 0; offset < phraseLength; offset++) {
      const word = written[hit.written + offset];
      if (used.has(word.offset)) continue;
      used.add(word.offset);
      positions.set(hit.spoken + offset, hit.written + offset);
      const timed = spoken[hit.spoken + offset];
      result.push({ ...timed, offset: from + word.offset, endOffset: from + word.endOffset });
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
      let i = 0;
      let j = 0;
      while (i < n && j < m) {
        const word = written[last.book + j + 1];
        const timed = spoken[last.audio + i + 1];
        if (word.word === timed.word) {
          if (!used.has(word.offset)) {
            used.add(word.offset);
            result.push({ ...timed, offset: from + word.offset, endOffset: from + word.endOffset });
          }
          i++;
          j++;
        } else if (scores[i + 1][j] >= scores[i][j + 1]) i++;
        else j++;
      }
    }
    last = { audio, book };
  }
  // A clip can begin or end inside a sentence. Recover exact neighboring
  // words from the edge of a confirmed phrase without linking a new passage.
  const confirmed = [...positions];
  for (const [edge, direction] of [[confirmed[0], -1], [confirmed.at(-1), 1]]) {
    if (!edge) continue;
    const [audio, book] = edge;
    for (let distance = 1; distance <= 8; distance++) {
      const timed = spoken[audio + direction * distance];
      const word = written[book + direction * distance];
      if (!timed || !word || timed.word !== word.word || Math.abs(timed.start - spoken[audio].start) > 5) break;
      if (used.has(word.offset)) break;
      used.add(word.offset);
      result.push({ ...timed, offset: from + word.offset, endOffset: from + word.endOffset });
    }
  }
  return result.sort((a, b) => a.start - b.start);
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
  const byTime = [...items].sort((a, b) => a.start - b.start || b.offset - a.offset);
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
export function calibrateWindow(cues, reference) {
  const anchors = new Map(reference.filter(cue => !cue.estimated).map(cue => [cue.offset, cue.start]));
  const offsets = cues.filter(cue => !cue.estimated && cue.endOffset - cue.offset >= 4
    && anchors.has(cue.offset)).map(cue => anchors.get(cue.offset) - cue.start)
    .filter(delta => Math.abs(delta) <= 12).sort((a, b) => a - b);
  if (offsets.length < 6) return 0;
  const median = offsets[offsets.length >> 1];
  const agreeing = offsets.filter(delta => Math.abs(delta - median) <= 1.15);
  return agreeing.length >= Math.max(6, offsets.length * .7) ? median : 0;
}
export function guideNarration(text, transcript) {
  const script = tokens(text);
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

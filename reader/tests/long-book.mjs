// node --expose-gc --max-old-space-size=64 reader/tests/long-book.mjs
// A synthetic book and a timed excerpt, with no audio, network or device data.
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
const { tokens, createTimedWordAligner, narrationClock, mergeTimingEvidence } =
  await import(process.argv[2] ? pathToFileURL(process.argv[2]) : '../src/audiobook-alignment.js');

const text = Array.from({length: 100000}, (_, i) => 'voce' + i).join(' ');
const words = tokens(text);
const excerpt = words.slice(52000, 58000).map(({word}, i) =>
  ({text: word, start: i / 3, end: (i + 1) / 3}));
function memory() {
  global.gc();
  const {heapUsed, arrayBuffers} = process.memoryUsage();
  return heapUsed + arrayBuffers;
}
const baseline = memory();
const start = performance.now();
const align = createTimedWordAligner(text, 0, text.length, words);
const built = performance.now();
const indexBytes = memory() - baseline;
const cues = align([{words: excerpt}]);
assert.equal(cues.length, excerpt.length);
const clock = narrationClock(text, 180, cues, words);
for (let i = 0; i < cues.length; i++) {
  assert.equal(clock.wordAt(cues[i].offset).word, excerpt[i].text);
  assert.equal(cues[i].start, excerpt[i].start);
  assert.equal(cues[i].estimated, false);
}
const refresh = performance.now();
let merged = cues;
for (let i = 0; i < 120; i++) {
  merged = mergeTimingEvidence(merged, cues.slice(i * 40, i * 40 + 50));
}
const done = performance.now();
assert.deepEqual(merged, cues);
console.log({words: words.length, verified: cues.length, indexBytes,
  indexMs: Math.round(built - start), overlapMs: Math.round(done - refresh)});

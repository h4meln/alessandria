import test from 'node:test';
import assert from 'node:assert/strict';
import { openingAudioWindow } from '../src/opening-audio.js';

test('opening clips keep the same PCM clock across cache hits, jumps and EOF', async t => {
  const rate = 16000;
  const sample = i => (i % 319 - 159) / 160;
  let fetches = 0;
  const original = globalThis.OfflineAudioContext;
  t.after(() => {
    if (original) globalThis.OfflineAudioContext = original;
    else delete globalThis.OfflineAudioContext;
  });
  t.mock.method(globalThis, 'fetch', async (_, {headers}) => {
    assert.match(headers.Range, /^bytes=0-/);
    fetches++;
    return new Response(new Uint8Array(8), {status: 206});
  });
  globalThis.OfflineAudioContext = class {
    constructor(channels, length, sampleRate) {
      assert.equal(channels, 1);
      assert.equal(sampleRate, rate);
      this.length = length;
    }
    decodeAudioData() { return {duration: 390, length: 390 * rate}; }
    createBufferSource() {
      return {connect() {}, start: (_, start) => { this.first = start * rate; }};
    }
    startRendering() {
      return {getChannelData: () => Float32Array.from({length: this.length}, (_, i) => sample(this.first + i))};
    }
  };
  const cache = {};
  const controller = new AbortController();
  for (const [center, start, duration, reads] of [[0, 0, 24, 1], [51.3, 39, 24, 1],
    [300, 288, 24, 2], [294, 282, 24, 2], [382, 370, 20, 3], [14, 2, 24, 4]]) {
    const clip = await openingAudioWindow('fixture', center, controller.signal, cache);
    assert.equal(clip.start, start);
    assert.equal(fetches, reads);
    assert.ok(cache.samples.length <= 96 * rate);
    const bytes = new DataView(await clip.blob.arrayBuffer());
    assert.equal(bytes.byteLength, 44 + 2 * duration * rate);
    for (const i of [0, 1, 20005, duration * rate - 1]) {
      assert.equal(bytes.getInt16(44 + 2 * i, true), Math.round(Math.fround(sample(start * rate + i)) * 32767));
    }
  }
  controller.abort();
  await assert.rejects(openingAudioWindow('fixture', 14, controller.signal, cache), {name: 'AbortError'});
});

// Build reader/dist first. Uses the same browser setup as shelf-visual.mjs.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const browser = await chromium.launch({executablePath: process.env.CHROMIUM_PATH || undefined});
try {
  const page = await browser.newPage({viewport: {width: 390, height: 800}, hasTouch: true, reducedMotion: 'reduce'});
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await page.route('https://reader.test/**', route => {
    const path = new URL(route.request().url()).pathname;
    const file = path === '/' ? 'index.html' : path.slice(1);
    return route.fulfill({path: fileURLToPath(new URL('../dist/' + file, import.meta.url))});
  });
  await page.goto('https://reader.test/');
  await page.locator('#shelves').waitFor({state: 'attached'});
  await page.evaluate(async () => {
    const book = (kind, filename) => ({id: crypto.randomUUID(), kind, filename, title: filename, author: '',
      page: 0, pageCount: 1, time: 0, marks: {}, ink: {}, edits: {}, tags: [], created: Date.now()});
    const ebook = book('text', 'test.txt');
    const audio = book('audio', 'test.wav');
    audio.ebookLink = {bookId: ebook.id};
    audio.transcriptComplete = true;
    audio.transcriptionPaused = true;
    audio.transcript = [];
    let text = '';
    for (let i = 0; i < 10000; i += 10) {
      const words = [];
      for (let j = i; j < i + 10; j++) {
        const printed = 'voce' + j;
        text += printed + (j % 10 === 9 ? '. ' : ' ');
        // Force one genuine gap between measured words.
        words.push({text: j === 28 ? 'errore' : printed, start: j * .4, end: (j + 1) * .4});
      }
      audio.transcript.push({text: words.map(w => w.text).join(' '), words, start: i * .4, end: (i + 10) * .4});
    }
    const wav = new DataView(new ArrayBuffer(44 + 8000 * 2 * 90));
    for (const [offset, tag] of [[0, 'RIFF'], [8, 'WAVEfmt '], [36, 'data']]) {
      for (let i = 0; i < tag.length; i++) wav.setUint8(offset + i, tag.charCodeAt(i));
    }
    for (const [offset, n] of [[4, wav.byteLength - 8], [16, 16], [24, 8000], [28, 16000], [40, wav.byteLength - 44]]) {
      wav.setUint32(offset, n, true);
    }
    for (const [offset, n] of [[20, 1], [22, 1], [32, 2], [34, 16]]) wav.setUint16(offset, n, true);
    const request = indexedDB.open('alessandria', 1);
    const db = await new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    });
    const tx = db.transaction(['books', 'files'], 'readwrite');
    for (const item of [ebook, audio]) tx.objectStore('books').add(item);
    tx.objectStore('files').add({id: ebook.id, files: [new Blob([text], {type: 'text/plain'})]});
    tx.objectStore('files').add({id: audio.id, files: [new Blob([wav.buffer], {type: 'audio/wav'})]});
    await new Promise((resolve, reject) => { tx.oncomplete = resolve; tx.onabort = () => reject(tx.error); });
    db.close();
    localStorage.lastBook = ebook.id;
    localStorage.settings = JSON.stringify({resume: true});
  });
  await page.reload();
  await page.waitForFunction(() => document.querySelector('.reflow-page .page-text') && document.querySelector('#audio').readyState);
  await page.locator('#reader-body').press('Enter');
  await page.locator('#reader:not([data-controls])').waitFor();
  await page.evaluate(() => {
    const audio = document.querySelector('#audio');
    audio.muted = true;
    window.seeks = [];
    window.taps = [];
    const highlighted = name => [...CSS.highlights.get(name) ?? []][0]?.toString();
    document.addEventListener('pointerup', () => {
      window.taps.push([audio.currentTime, highlighted('spoken-word'), highlighted('estimated-spoken-word')]);
    });
    audio.addEventListener('seeked', () => window.seeks.push(audio.currentTime));
  });
  const targets = [10, 4, 12, 16, 7, 5, 14, 9, 11, 6, 28];
  for (const [i, n] of targets.entries()) {
    const point = await page.evaluate(n => {
      const node = document.querySelector('.reflow-page .page-text').firstChild;
      const word = 'voce' + n;
      const at = node.data.search(new RegExp(word + '\\b'));
      const range = document.createRange();
      range.setStart(node, at);
      range.setEnd(node, at + word.length);
      const rect = range.getBoundingClientRect();
      return [rect.left + rect.width / 2, rect.top + rect.height / 2];
    }, n);
    await page.touchscreen.tap(...point);
    const [time, verified, estimate] = await page.evaluate(i => window.taps[i], i);
    assert.ok(Math.abs(time - n * .4) < (n === 28 ? .15 : .02), 'wrong seek target for ' + n);
    assert.equal(verified, n === 28 ? undefined : 'voce' + n);
    assert.equal(estimate, n === 28 ? 'voce28' : undefined);
    await page.waitForFunction(i => window.seeks.length > i, i);
  }
  await page.waitForFunction(() => document.querySelector('#audio').currentTime >= 12.1);
  assert.equal(await page.evaluate(() => window.seeks.length), targets.length);
  assert.deepEqual(errors, []);
  console.log('Ten measured seeks and one estimated seek selected the right words immediately.');
} finally {
  await browser.close();
}

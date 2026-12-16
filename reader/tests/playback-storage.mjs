// Same Playwright and CHROMIUM_PATH setup as shelf-visual.mjs.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const browser = await chromium.launch({executablePath: process.env.CHROMIUM_PATH || undefined});
try {
  const page = await browser.newPage();
  await page.route('https://reader.test/**', route => route.request().url().endsWith('/storage.js')
    ? route.fulfill({path: fileURLToPath(new URL('../src/storage.js', import.meta.url)), contentType: 'text/javascript'})
    : route.fulfill({body: '<!doctype html>', contentType: 'text/html'}));
  await page.goto('https://reader.test/');
  await page.evaluate(async () => {
    const storage = await import('/storage.js');
    const audio = {id: 'audio', kind: 'audio', time: 87, marks: {12: true}, edits: {'segment-0': 'Edited'},
      ink: {1: [{ranges: [[0, 4]]}]}, ebookLink: {bookId: 'text'}, transcript: [{text: 'Example'}]};
    await storage.addBook(audio, [new Blob(['original'])]);
    await storage.addBook({id: 'text', kind: 'text', page: 17}, []);
    await storage.saveAudioPosition(audio.id, 12.25);
    await storage.saveAudioPosition(audio.id, 15.75);
  });
  await page.reload();
  const result = await page.evaluate(async () => {
    const {allBooks, openFiles, saveBook, saveBooks, saveAudioPosition, removeBook, addBook} = await import('/storage.js');
    const read = async () => (await allBooks()).find(book => book.kind === 'audio');
    const resumed = await read();
    const data = await (await openFiles(resumed.id)).files[0].text();
    let failed = false;
    try { await saveBook({...resumed, time: 0, invalid: () => {}}); }
    catch { failed = true; }
    const afterFailure = (await read()).time;
    await saveBooks([{...resumed, time: 0}]);
    const reset = (await read()).time;
    await saveAudioPosition(resumed.id, 28);
    await removeBook(resumed.id);
    await addBook({id: 'audio', kind: 'audio', time: 3}, []);
    const replacement = (await read()).time;
    return {resumed, data, failed, afterFailure, reset, replacement,
      page: (await allBooks()).find(book => book.kind === 'text').page};
  });
  assert.deepEqual(result, {
    resumed: {id: 'audio', kind: 'audio', time: 15.75, marks: {12: true}, edits: {'segment-0': 'Edited'},
      ink: {1: [{ranges: [[0, 4]]}]}, ebookLink: {bookId: 'text'}, transcript: [{text: 'Example'}]},
    data: 'original', failed: true, afterFailure: 15.75, reset: 0, replacement: 3, page: 17,
  });
  console.log('Resume, annotations, failed saves, reset and deletion passed.');
} finally {
  await browser.close();
}

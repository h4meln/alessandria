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
  const wordPoint = n => page.evaluate(n => {
    const node = document.querySelector('.reflow-page .page-text').firstChild;
    const word = 'voce' + n;
    const at = node.data.search(new RegExp(word + '\\b'));
    const range = document.createRange();
    range.setStart(node, at);
    range.setEnd(node, at + word.length);
    const rect = range.getBoundingClientRect();
    return [rect.left + rect.width / 2, rect.top + rect.height / 2];
  }, n);
  const single = await wordPoint(10);
  await page.touchscreen.tap(...single);
  await page.locator('#reader[data-controls]').waitFor();
  assert.equal(await page.locator('#audio').evaluate(audio => audio.paused && audio.currentTime === 0), true);
  await page.touchscreen.tap(...single);
  await page.locator('#reader:not([data-controls])').waitFor();
  assert.equal(await page.evaluate(() => window.seeks.length), 0);
  const targets = [10, 4, 12, 16, 7, 5, 14, 9, 11, 6, 28];
  for (const [i, n] of targets.entries()) {
    const point = await wordPoint(n);
    await page.touchscreen.tap(...point);
    await page.touchscreen.tap(...point);
    const [time, verified, estimate] = await page.evaluate(() => window.taps.at(-1));
    assert.ok(Math.abs(time - n * .4) < (n === 28 ? .15 : .02), 'wrong seek target for ' + n);
    assert.equal(verified, n === 28 ? undefined : 'voce' + n);
    assert.equal(estimate, n === 28 ? 'voce28' : undefined);
    await page.waitForFunction(i => window.seeks.length > i, i);
  }
  await page.waitForFunction(() => document.querySelector('#audio').currentTime >= 12.1);
  assert.equal(await page.evaluate(() => window.seeks.length), targets.length);
  assert.equal(await page.locator('#reader').getAttribute('data-controls'), null);
  await page.mouse.dblclick(...await wordPoint(9));
  await page.waitForFunction(n => window.seeks.length === n, targets.length + 1);
  assert.equal(await page.evaluate(() => window.taps.at(-1)[1]), 'voce9');
  // Both contacts are short but the WebView can deliver pointerup very late.
  await page.evaluate(async ([clientX, clientY]) => {
    const target = document.elementFromPoint(clientX, clientY);
    const event = type => new PointerEvent(type, {clientX, clientY, pointerType:'touch',
      pointerId:23, button:0, bubbles:true, isPrimary:true});
    target.dispatchEvent(event('pointerdown'));
    target.dispatchEvent(event('pointerup'));
    target.dispatchEvent(event('pointerdown'));
    const delayed = event('pointerup');
    await new Promise(resolve => setTimeout(resolve, 650));
    target.dispatchEvent(delayed);
  }, await wordPoint(11));
  assert.equal(await page.evaluate(() => window.taps.at(-1)[1]), 'voce11');
  await page.waitForFunction(n => window.seeks.length === n, targets.length + 2);
  await page.locator('#reader-body').press('Enter');
  const toggle = page.locator('#linked-play-toggle');
  await toggle.click();
  await page.waitForFunction(() => document.querySelector('#audio').paused);
  // Only one word remains in the audio. The old three-cue gate prevented resume.
  await page.evaluate(() => window.playbackCommand('seek', 89650));
  await page.waitForFunction(() => window.seeks.at(-1) >= 89.64);
  const count = await page.evaluate(() => window.seeks.length);
  await page.evaluate(() => {
    const audio = document.querySelector('#audio');
    audio.addEventListener('play', () => { window.resumeTime = audio.currentTime; audio.pause(); }, {once: true});
  });
  await toggle.click();
  await page.waitForFunction(() => window.resumeTime !== undefined, undefined, {timeout: 2000});
  assert.ok(Math.abs(await page.evaluate(() => window.resumeTime) - 89.65) < .15);
  assert.equal(await page.evaluate(() => window.seeks.length), count);
  // Simulate the bridge reporting zero for completed chunks in a long book.
  await page.evaluate(async () => {
    const db = await new Promise(resolve => {
      indexedDB.open('alessandria', 1).onsuccess = event => resolve(event.target.result);
    });
    const tx = db.transaction('books', 'readwrite');
    const store = tx.objectStore('books');
    store.getAll().onsuccess = event => {
      const audio = event.target.result.find(item => item.kind === 'audio');
      Object.assign(audio, {transcriptComplete: false, transcriptionPaused: false,
        pendingTranscription: 'device', continuousTranscription: 'running'});
      store.put(audio);
    };
    await new Promise((resolve, reject) => { tx.oncomplete = resolve; tx.onabort = () => reject(tx.error); });
    db.close();
  });
  await page.addInitScript(() => {
    window.through = .045;
    window.runs = 0;
    let stopped = false;
    window.AndroidWhisper = {
      hasWork: () => false, begin: () => '', append: () => true, startWindow: () => false,
      start: () => { stopped = false; window.runs++; return true; },
      cancel: () => { stopped = true; }, discard: () => {},
      status: () => JSON.stringify(stopped ? {state:'stopped'} : {state:'running', cursor:0,
        progress:0, backend:'CPU', preview:[], through:window.through}),
      requestPriorityClip: () => false,
    };
  });
  await page.reload();
  const progress = page.locator('#linked-preparation output');
  await page.waitForFunction(() => document.querySelector('#linked-preparation output')?.textContent === '0.05%');
  await page.evaluate(() => { window.through = 11.25; });
  await page.waitForFunction(() => document.querySelector('#linked-preparation output').textContent === '12.5%');
  for (const width of [320, 360, 390]) {
    await page.setViewportSize({width, height:800});
    assert.ok(await page.evaluate(() => {
      const badge = document.querySelector('#linked-preparation');
      return !badge.hidden && badge.getBoundingClientRect().left >=
        document.querySelector('.linked-reader-transport').getBoundingClientRect().right;
    }), 'progress overlaps the player at ' + width);
  }
  await page.evaluate(() => {
    const button = document.querySelector('#pause-transcription');
    button.click();
    button.click();
  });
  await page.waitForFunction(() => window.runs === 2, undefined, {timeout: 5000});
  assert.equal(await progress.textContent(), '12.5%');
  assert.equal(await page.locator('#linked-preparation .transcribe-label span').textContent(), 'Transcribing');
  // Leave two holes in the next pages. A busy worker must not block playback
  // or make a failed request count as a completed window.
  await page.evaluate(async () => {
    const db = await new Promise(resolve => {
      indexedDB.open('alessandria',1).onsuccess = e=>resolve(e.target.result);
    });
    const tx=db.transaction('books','readwrite');
    const store=tx.objectStore('books');
    store.getAll().onsuccess=e=>{
      const b=e.target.result.find(item=>item.kind==='audio');
      b.transcript=b.transcript.filter((_,i)=>!(i>=2&&i<6 || i>=10&&i<15));
      b.time=1;
      store.put(b);
    };
    await new Promise(resolve=>tx.oncomplete=resolve);
    db.close();
  });
  // Repeat through the Android channel, where the browser's controls are hidden.
  await page.addInitScript(() => {
    window.nativeState = {};
    window.AndroidMaterial = {event:(key,json)=>window.nativeState[key]=JSON.parse(json)};
  });
  await page.reload();
  await page.waitForFunction(()=>window.nativeState.reader?.ready && document.querySelector('.reflow-page .page-text') && window.nativeState.audio?.duration);
  const command = (op,value)=>page.evaluate(([op,value])=>window.materialCommand({op,value}),[op,value]);
  await page.evaluate(()=>{
    window.windowsRequested=[];
    window.AndroidWhisper.requestPriorityClip=(_,id,center)=>{
      if(document.querySelector('#audio').paused)return false;
      window.windowsRequested.push(center);
      return window.windowsRequested.length>1;
    };
    window.AndroidWhisper.priorityResult=()=>JSON.stringify({segments:[]});
    window.AndroidWhisper.releasePriorityClip=()=>{};
  });
  await command('seek',4);
  await page.waitForFunction(()=>Math.abs(window.nativeState.audio.time-4)<.05);
  await command('media','toggle');
  await page.waitForFunction(()=>!window.nativeState.audio.paused);
  await page.waitForFunction(()=>window.windowsRequested.length>=3,undefined,{timeout:8500});
  const requested=await page.evaluate(()=>window.windowsRequested);
  assert.ok(requested.some(center=>center>10 && center<90),'No look-ahead window');
  assert.ok(Math.max(...requested)-Math.min(...requested)>5,'Refill stalled on one clip');
  console.log('Simulated busy worker, repeated page refill and Flutter media commands passed.');
  await command('media','toggle');
  await page.waitForFunction(()=>window.nativeState.audio.paused);
  await command('layout','spread');
  assert.equal(await page.evaluate(()=>window.nativeState.reader.layout),'spread');
  await command('close');
  await page.waitForFunction(()=>!window.nativeState.reader);
  assert.ok(await page.evaluate(()=>window.nativeState.library.books.every(b=>!b.transcript&&!b.ink)));
  assert.deepEqual(errors, []);
  console.log('Single taps toggled controls. Double taps and mouse double-click sought once with immediate highlights. Play resumed without seeking.');
  console.log('Fractional progress, decoded time and rapid transcription restart passed.');
} finally {
  await browser.close();
}

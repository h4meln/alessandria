// Build reader/dist first. Run with Playwright installed or PLAYWRIGHT_MODULE
// pointing to its package. Set CHROMIUM_PATH for a system Chromium browser.
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';

const require = createRequire(import.meta.url);
const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const directory = path.dirname(fileURLToPath(import.meta.url));
const dist = path.resolve(directory, '../dist');
const golden = path.join(directory, 'golden');
const update = process.argv.includes('--update');
const mime = {'.html':'text/html', '.js':'application/javascript', '.css':'text/css', '.woff2':'font/woff2'};
const browser = await chromium.launch({executablePath:process.env.CHROMIUM_PATH || undefined});
const page = await browser.newPage({reducedMotion:'reduce',viewport:{width:360,height:800},deviceScaleFactor:1});
const external = [], errors = [];
page.on('pageerror', error => errors.push(error.message));
try {
  await page.route('**/*', async route => {
    const url = new URL(route.request().url());
    if (url.origin !== 'https://reader.test') { external.push(url.origin); return route.abort(); }
    const file = path.join(dist, url.pathname === '/' ? 'index.html' : url.pathname);
    return route.fulfill({path:file,contentType:mime[path.extname(file)] || 'application/octet-stream'});
  });
  await page.goto('https://reader.test/');
  await page.locator('#shelves').waitFor({state:'attached'});
  await page.evaluate(async () => {
    const request = indexedDB.open('alessandria', 1);
    const db = await new Promise((resolve,reject) => {request.onsuccess=()=>resolve(request.result); request.onerror=()=>reject(request.error);});
    const tx = db.transaction('books','readwrite');
    for (let i=0; i<36; i++) {
      const title = 'Collected essays ' + String(i+1).padStart(2,'0');
      tx.objectStore('books').put({id:'00000000-0000-4000-8000-'+String(i).padStart(12,'0'),title,filename:title+'.txt',
        author:'Library edition',kind:'text',format:'TXT',tags:[],added:1000+i,pageCount:80+i*5,coverChecked:true});
    }
    await new Promise((resolve,reject)=>{tx.oncomplete=resolve;tx.onerror=()=>reject(tx.error);});
    db.close();
  });
  await page.reload();
  await page.locator('.book').first().waitFor();
  if (update) await fs.mkdir(golden,{recursive:true});
  for (const width of [360,600,840,1200,1600]) {
    await page.setViewportSize({width,height:800});
    await page.evaluate(()=>document.fonts.ready);
    await page.waitForTimeout(400);
    const shot = await page.screenshot({animations:'disabled',clip:{x:0,y:0,width,height:400}});
    const target = path.join(golden,'shelf-'+width+'.png');
    if (update) await fs.writeFile(target, shot);
    else {
      const baseline = await fs.readFile(target);
      const changed = await page.evaluate(async ([a,b]) => {
        async function pixels(data) {
          const image = new Image(); image.src='data:image/png;base64,'+data; await image.decode();
          const c=document.createElement('canvas');c.width=image.width;c.height=image.height;
          const ctx=c.getContext('2d');ctx.drawImage(image,0,0);return ctx.getImageData(0,0,c.width,c.height).data;
        }
        const [old,current]=await Promise.all([pixels(a),pixels(b)]);
        if (old.length!==current.length) return 1;
        let changes=0;
        for(let i=0;i<old.length;i+=4) if(Math.max(...[0,1,2].map(j=>Math.abs(old[i+j]-current[i+j])))>20) changes++;
        return 4*changes/old.length;
      },[baseline.toString('base64'),shot.toString('base64')]);
      assert.ok(changed<.01,`Shelf at ${width}px changed by ${(100*changed).toFixed(2)}%`);
    }
  }
  // Check the rendered solid, not just the gesture state on its button. A
  // variable overridden on the nested model once made every pull look full.
  await page.setViewportSize({width:360,height:800});
  await page.waitForTimeout(300);
  const book = page.locator('.book:not(.is-horizontal)').nth(2);
  await book.scrollIntoViewIfNeeded();
  const point = await book.evaluate(el => {
    const r = el.querySelector('.inspection-spine').getBoundingClientRect();
    return {x:(r.left+r.right)/2,y:(r.top+r.bottom)/2};
  });
  assert.ok(point, 'spine has a touch target');
  const session = await page.context().newCDPSession(page);
  const touch = (type, dx) => session.send('Input.dispatchTouchEvent', {
    type, touchPoints: dx === undefined ? [] : [{x:point.x + dx, y:point.y}],
  });
  const depth = () => book.locator('.book-carriage').evaluate(el =>
    new DOMMatrix(getComputedStyle(el).transform).m43);
  await touch('touchStart', 0);
  await page.waitForTimeout(380);
  const extended = await depth();
  const board = await book.locator('.inspection-front').boundingBox();
  assert.ok(board.x >= 0 && board.x + board.width <= 360, 'extended cover fits the viewport');
  assert.ok(extended > 70);
  await touch('touchCancel');
  assert.equal(await page.locator('#details').evaluate(el => el.open), false);
  for (const width of [600, 840, 1200]) {
    await page.setViewportSize({width,height:800});
    await page.waitForTimeout(200);
    if (await page.locator('.shelf:has(.is-leaning):has(.shelf-stack)').count()) break;
  }
  const row = page.locator('#shelves .shelf:has(.is-leaning):has(.shelf-stack)').first();
  await row.scrollIntoViewIfNeeded();
  const slots = await row.locator('.book').evaluateAll(books => books.map(book => {
    const corners = [...book.querySelectorAll('.spine-corner')].map(c => c.getBoundingClientRect());
    return {id:book.dataset.bookId,x:corners.reduce((s,p)=>s+p.x,0)/4,y:corners.reduce((s,p)=>s+p.y,0)/4,
      stacked:book.classList.contains('is-horizontal')};
  }));
  await row.evaluate(el => {
    window.sweepVisits = [];
    el.addEventListener('shelfextract', e=>window.sweepVisits.push(e.target.dataset.bookId),true);
  });
  const dispatch = (type, p) => session.send('Input.dispatchTouchEvent', {type,touchPoints:p?[{x:p.x,y:p.y}]:[]});
  const upright = slots.filter(slot=>!slot.stacked);
  const stacked = slots.filter(slot=>slot.stacked);
  for (const stack of stacked) {
    await dispatch('touchStart', upright[0]);
    for (const spine of upright.slice(1)) await dispatch('touchMove',spine);
    await dispatch('touchMove', stack);
    await page.waitForFunction(id=>document.querySelector('.sweep-current')?.dataset.bookId===id, stack.id);
    const travel = await row.locator('.sweep-current .book-carriage').evaluate(el => {
      const m = new DOMMatrix(getComputedStyle(el).transform);
      return [m.m41,m.m42,m.m43,m.m11,m.m22,m.m33];
    });
    assert.ok(travel[0]===0 && travel[1]===0 && travel[2]>70 && travel.slice(3).every(v=>v===1),
      'the horizontal book travels along the shelf normal without rotating');
    await dispatch('touchEnd');
    await page.waitForFunction(()=>document.querySelector('#details').open);
    const title = await page.locator('#detail-title').textContent();
    const label = await row.locator(`[data-book-id="${stack.id}"]`).getAttribute('aria-label');
    assert.ok(label.startsWith(title + ','), 'release opens the last stacked spine under the finger');
    await page.keyboard.press('Escape');
    await page.waitForTimeout(250);
  }
  const visits = await page.evaluate(()=>window.sweepVisits);
  assert.ok(slots.every(slot=>visits.includes(slot.id)), 'sweep visits every upright, leaning and stacked book');
  assert.equal(await row.locator('.book-extracted').count(),0);
  await page.emulateMedia({reducedMotion:'no-preference'});
  await page.mouse.move(upright[0].x,upright[0].y);
  await page.waitForFunction(id=>document.querySelector('.sweep-current')?.dataset.bookId===id &&
    document.querySelector('.sweep-current').style.getPropertyValue('--extension')==='1',upright[0].id);
  // Read the pose in the input event itself: waiting for an animation would
  // hide a queue that falls behind on a fast pass or a direction change.
  await page.evaluate(() => {
    document.addEventListener('pointermove', event => {
      const book = document.querySelector('.sweep-current');
      const carriage = book?.querySelector('.book-carriage');
      window.inputPose = {x:event.clientX,y:event.clientY,device:event.pointerType,id:book?.dataset.bookId, depth:carriage
        ? new DOMMatrix(getComputedStyle(carriage).transform).m43 : 0,
        tails:document.querySelectorAll('.sweep-book:not(.sweep-current)').length};
    });
  });
  for (const device of ['mouse','touch']) {
    if (device === 'touch') await dispatch('touchStart', upright[0]);
    for (const slot of [upright[4],upright[1],upright[3],upright[0]]) {
      if (device === 'touch') await dispatch('touchMove',slot);
      else await page.mouse.move(slot.x,slot.y);
      await page.waitForFunction(([x,y,device])=>inputPose.device===device && Math.abs(inputPose.x-x)<2 && Math.abs(inputPose.y-y)<2,[slot.x,slot.y,device]);
      const pose = await page.evaluate(()=>window.inputPose);
      assert.equal(pose.id,slot.id,device+' selects the latest spine within the move event');
      assert.ok(pose.depth>100 && pose.tails>=1 && pose.tails<=2,JSON.stringify(pose));
    }
    await page.waitForTimeout(320);
    assert.equal(await row.locator('.sweep-current').getAttribute('data-book-id'),upright[0].id);
    if (device === 'touch') {
      await dispatch('touchEnd');
      await page.waitForFunction(()=>document.querySelector('#details').open);
      await page.keyboard.press('Escape');
    }
  }
  await page.mouse.move(4,4);
  await page.waitForFunction(()=>!document.querySelector('.sweep-book'));
  await page.emulateMedia({reducedMotion:'reduce'});
  const widths = await page.locator('#shelves .shelf .book').evaluateAll(books => books.map(el => {
    const pages = 80 + (Number(el.dataset.bookId.slice(-12)) - 1) * 5;
    const expected = Math.max(1.05, .48 + pages * .0042) * parseFloat(getComputedStyle(document.documentElement).fontSize);
    return {expected,depth:el.querySelector('.inspection-spine').offsetWidth,
      slot:el.matches('.is-horizontal') ? el.offsetHeight : el.offsetWidth};
  }));
  assert.ok(widths.every(({expected,depth,slot})=>Math.abs(depth-expected)<1 && Math.abs(slot-depth)<=1),
    'each solid and its slot use the same page-count scale in every row');
  assert.equal(await page.evaluate(()=>document.getAnimations().filter(a=>a.id==='shelf-placement').length),0);
  const parallel = await page.locator('#shelves .shelf').evaluateAll(rows => rows.map(row=>getComputedStyle(row).transform));
  assert.equal(new Set(parallel).size, 1);
  assert.equal(await page.evaluate(()=>new DOMMatrix(getComputedStyle(document.querySelector('#shelves .shelf')).transform).m34),0);
  await session.detach();
  await page.locator('#shelf-list-toggle').click();
  const list = page.locator('#shelf-world li button');
  await list.last().focus();
  await page.keyboard.press('Enter');
  await page.locator('#details-close').click();
  await page.setViewportSize({width:360,height:800});
  await page.evaluate(()=>document.documentElement.style.fontSize='150%');
  await list.first().waitFor({state:'visible'});
  await page.waitForFunction(()=>document.querySelector('#shelf-world li button')?.getBoundingClientRect().height>=44);
  const metrics = await page.evaluate(()=>{
    const el=document.querySelector('#shelf-world li button');
    const rect=el.getBoundingClientRect();
    const ctx=document.createElement('canvas').getContext('2d');
    const rgb=value=>{ctx.fillStyle=value;ctx.fillRect(0,0,1,1);return [...ctx.getImageData(0,0,1,1).data].slice(0,3);};
    const luminance=c=>rgb(c).map(x=>x/255).map(x=>x<=.04045?x/12.92:((x+.055)/1.055)**2.4)
      .reduce((l,x,i)=>l+x*[.2126,.7152,.0722][i],0);
    const style=getComputedStyle(el), a=luminance(style.color), b=luminance(style.backgroundColor);
    return {height:rect.height,right:rect.right,contrast:(Math.max(a,b)+.05)/(Math.min(a,b)+.05)};
  });
  assert.ok(metrics.height>=44 && metrics.right<=361,JSON.stringify(metrics));
  assert.ok(metrics.contrast>=4.5,JSON.stringify(metrics));
  await page.emulateMedia({reducedMotion:'no-preference'});
  await page.evaluate(()=>localStorage.removeItem('shelfList'));
  await page.addInitScript(() => {
    window.firstShelfVisibility = [];
    new MutationObserver(records => {
      for (const record of records) {
        if (!record.target.matches?.('.shelf')) continue;
        const carriage = record.target.querySelector('[data-placement-pending] .book-carriage');
        if (carriage) window.firstShelfVisibility.push(getComputedStyle(carriage).visibility);
      }
    }).observe(document,{subtree:true,childList:true});
  });
  await page.reload();
  const firstShelf = page.locator('#shelves .shelf').first();
  await firstShelf.locator('.book').first().waitFor({state:'attached'});
  await page.waitForFunction(()=>document.querySelector('#shelves .shelf')?.getAnimations({subtree:true}).some(a=>a.id==='shelf-placement'));
  await page.waitForFunction(()=>!document.querySelector('#shelves .shelf').getAnimations({subtree:true}).some(a=>a.id==='shelf-placement'));
  await page.evaluate(()=>{const scroll=document.querySelector('#shelf-scroll');scroll.scrollTop=scroll.scrollHeight;});
  await page.waitForFunction(()=>document.querySelector('#shelves .shelf').getBoundingClientRect().bottom<0);
  await page.waitForFunction(()=>!document.querySelector('#shelves .shelf').getAnimations({subtree:true}).some(a=>a.id==='shelf-placement'));
  await page.evaluate(()=>document.querySelector('#shelf-scroll').scrollTop=0);
  await firstShelf.locator('.book').first().waitFor({state:'attached'});
  await page.waitForTimeout(100);
  assert.equal(await firstShelf.evaluate(row=>row.getAnimations({subtree:true}).filter(a=>a.id==='shelf-placement').length),0);
  assert.ok(await page.evaluate(()=>firstShelfVisibility.length && firstShelfVisibility.every(v=>v==='hidden')));
  await page.waitForFunction(()=>!document.querySelector('#shelves .shelf').getAnimations({subtree:true}).length);
  await firstShelf.locator('.book').first().focus();
  await page.keyboard.press('Enter');
  await page.locator('#details-close').click();
  await page.waitForTimeout(160);
  assert.equal(await firstShelf.evaluate(row=>row.getAnimations({subtree:true}).filter(a=>a.id==='shelf-placement').length),0);
  assert.deepEqual(errors,[]);assert.deepEqual(external,[]);
  console.log('Five shelf widths, keyboard selection, 150% type, reduced motion and offline requests passed.',metrics);
} finally { await browser.close(); }

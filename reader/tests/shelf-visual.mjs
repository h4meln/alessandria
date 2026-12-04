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
  const book = page.locator('.book:not(.is-horizontal)').nth(2);
  await book.scrollIntoViewIfNeeded();
  const point = await book.evaluate(el => {
    const r = el.getBoundingClientRect();
    const y = (r.top + r.bottom) / 2;
    for (let x = Math.ceil(r.left); x < r.right; x++)
      if (document.elementFromPoint(x, y)?.closest('.book') === el) return {x, y};
  });
  assert.ok(point, 'spine has a touch target');
  const session = await page.context().newCDPSession(page);
  const touch = (type, dx) => session.send('Input.dispatchTouchEvent', {
    type, touchPoints: dx === undefined ? [] : [{x:point.x + dx, y:point.y}],
  });
  const depth = () => book.locator('.inspection-model').evaluate(el =>
    new DOMMatrix(getComputedStyle(el).transform).m43);
  await touch('touchStart', 0);
  await touch('touchMove', -52);
  const extended = await depth();
  const board = await book.locator('.inspection-front').boundingBox();
  assert.ok(board.x >= 0 && board.x + board.width <= 360, 'extended cover fits the viewport');
  await touch('touchMove', -30);
  const halfway = await depth();
  await touch('touchMove', 6);
  assert.ok(extended > 0 && Math.abs(halfway / extended - .5) < .02 && Math.abs(await depth()) < 1);
  await touch('touchEnd');
  assert.equal(await page.locator('#details').evaluate(el => el.open), false);
  await session.detach();
  await page.locator('#shelf-view-open').click();
  await page.locator('#shelf-list-toggle').click();
  const list = page.locator('#shelf-world li button');
  await list.last().focus();
  await page.keyboard.press('Enter');
  assert.equal(await page.locator('#details').evaluate(el=>el.open),true);
  await page.keyboard.press('Escape');
  await page.setViewportSize({width:360,height:800});
  await page.evaluate(()=>document.documentElement.style.fontSize='150%');
  const metrics = await list.first().evaluate(el=>{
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
  assert.deepEqual(errors,[]);assert.deepEqual(external,[]);
  console.log('Five shelf widths, keyboard selection, 150% type, reduced motion and offline requests passed.',metrics);
} finally { await browser.close(); }

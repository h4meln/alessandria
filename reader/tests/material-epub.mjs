// Generated mixed-content EPUB. Exercise the same native messages that Dart receives.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import {ZipWriter,Uint8ArrayWriter,TextReader} from '@zip.js/zip.js';

const zip=new ZipWriter(new Uint8ArrayWriter(),{useWebWorkers:false,level:0});
for(const [file,text] of Object.entries({
  'META-INF/container.xml':'<container><rootfiles><rootfile full-path="Book/main.opf"/></rootfiles></container>',
  'Book/main.opf':'<package><manifest><item id="c" href="c.xhtml"/></manifest><spine><itemref idref="c"/></spine></package>',
  'Book/c.xhtml':'<style>.line-of-poetry {display:block}</style><body><p>Prologue</p><div class="poem"><div>First verse<br/>Second verse</div><div><span class="line-of-poetry">Third verse</span><span class="line-of-poetry">Last line</span></div></div><table><tr><td>Table text</td></tr></table><aside>Aside text</aside><ul><li><p>Once only</p></li></ul><p>Closing words<a epub:type="noteref" href="notes.xhtml#fn1"><sup>1</sup></a></p></body>',
  'Book/notes.xhtml':'<aside id="fn1" role="doc-footnote"><p>The full note.</p><script>window.pwned=1</script><a role="doc-backlink">Back</a></aside>',
})) await zip.add(file,new TextReader(text));
const bytes=[...await zip.close()];
const {chromium}=createRequire(import.meta.url)(process.env.PLAYWRIGHT_MODULE||'playwright');
const browser=await chromium.launch({executablePath:process.env.CHROMIUM_PATH||undefined});
try{
  const page=await browser.newPage({viewport:{width:390,height:820},hasTouch:true});
  const errors=[];
  page.on('pageerror',err=>{errors.push(err.message);console.error(err.message);});
  await page.addInitScript(()=>{
    window.updates={};
    window.AndroidMaterial={event:(name,json)=>window.updates[name]=JSON.parse(json)};
  });
  await page.route('https://reader.test/**',route=>{
    const file=new URL(route.request().url()).pathname.slice(1)||'index.html';
    return route.fulfill({path:fileURLToPath(new URL('../dist/'+file,import.meta.url))});
  });
  await page.goto('https://reader.test/');
  await page.waitForFunction(()=>window.updates.library);
  await page.evaluate(async data=>{
    const req=indexedDB.open('alessandria',1);
    const db=await new Promise(resolve=>req.onsuccess=()=>resolve(req.result));
    const tx=db.transaction(['books','files'],'readwrite');
    tx.objectStore('books').add({id:'poem',kind:'epub',filename:'poem.epub',title:'Poem',author:'',
      marks:{0:true},ink:{},edits:{},time:0,page:0,tags:[],created:Date.now()});
    tx.objectStore('files').add({id:'poem',files:[new Blob([new Uint8Array(data)],{type:'application/epub+zip'})]});
    await new Promise(resolve=>tx.oncomplete=resolve);
    db.close();
  },bytes);
  await page.reload();
  await page.waitForFunction(()=>window.updates.library?.books.length);
  const command=(op,value)=>page.evaluate(({op,value})=>window.materialCommand({op,value,id:'poem'}),{op,value});
  await command('open');
  await page.waitForFunction(()=>window.updates.reader?.ready && document.querySelector('.page-text'));
  const text=await page.locator('.reflow-page .page-text').first().textContent();
  assert.match(text,/Third verse\s+Last line/);
  for(const phrase of ['Prologue','First verse','Second verse','Last line','Table text','Aside text','Once only','Closing words']){
    assert.equal(text.split(phrase).length,2,phrase+' in '+text);
  }
  await page.locator('.reflow-page .epub-note').first().tap();
  assert.equal(await page.evaluate(()=>window.updates.note),'The full note.');
  await command('appearance','text-larger');
  assert.equal(await page.evaluate(()=>window.updates.reader.readingSize),110);
  await command('tool','marker');
  assert.equal(await page.evaluate(()=>window.updates.reader.tool),'marker');
  await command('tool','read');
  await page.evaluate(()=>window.materialCommand({op:'search',value:'Second verse',request:1}));
  assert.equal(await page.evaluate(()=>window.updates.reply.value[0].match),'Second verse');
  await command('close');
  assert.equal(await page.evaluate(()=>window.updates.reader),null);
  await command('open');
  await page.waitForFunction(()=>window.updates.reader?.ready && document.querySelector('.page-text'));
  assert.equal(await page.evaluate(()=>window.updates.reader.readingSize),110);
  assert.equal(await page.evaluate(()=>window.updates.reader.marked),true);
  await command('close');
  assert.deepEqual(errors,[]);
  console.log('Mixed EPUB, external note, reader bridge, typography, drawing tools and search passed.');
}finally{await browser.close();}

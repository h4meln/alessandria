import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

const script=readFileSync(new URL('../public/upgrade.js',import.meta.url),'utf8');

async function transfer(fail=false){
  const events=[], files=new Map();
  const linked={id:'folder',kind:'audio',folderFile:{tree:'content://example/tree',documentId:'id'},
    transcript:[{text:'fixture'}],ebookLink:{bookId:'copied'}};
  const book={id:'copied',page:3,pageOffset:9,marks:{'3:9':true},edits:{3:'edited'}};
  const blob=new Blob([new Uint8Array(410000).fill(42)]);
  const records={
    books:{folder:linked,copied:book},
    files:{folder:{files:[blob]},copied:{files:[blob]},'audio-position,folder':{time:19.2}}
  };
  function request(value){
    const req={result:structuredClone(value)};
    queueMicrotask(()=>req.onsuccess());
    return req;
  }
  class FileReader{
    readAsDataURL(blob){
      blob.arrayBuffer().then(data=>{
        this.result='data:;base64,'+Buffer.from(data).toString('base64');
        this.onload();
      });
    }
  }
  const database={objectStoreNames:['books','files'],close(){},
    transaction(store){return {objectStore(){return {
      getAllKeys:()=>request(Object.keys(records[store])),
      get:key=>request(records[store][key])
    };}};}};
  database.objectStoreNames.contains=function(s){return this.includes(s);};
  const indexedDB={open(){
    const req={result:database};
    queueMicrotask(()=>req.onsuccess());
    return req;
  }};
  let name,size,parts,error;
  const Upgrade={
    progress(i,n,linked){events.push([i,n,linked]);},
    begin(id,bytes){name=id;size=bytes;parts=[];},
    chunk(base64){
      if(fail&&name==='copied.0')return 'No space';
      const buf=Buffer.from(base64,'base64');
      assert.ok(buf.length<=196608);
      parts.push(buf);
    },
    end(){
      const value=Buffer.concat(parts);
      assert.equal(value.length,size);
      files.set(name,value);
    },
    complete(message){error=message;}
  };
  const localStorage={getItem:()=>null,lastBook:'copied'};
  await runInNewContext(script,{Blob,FileReader,window:{Upgrade},indexedDB,localStorage});
  return {events,files,error,linked};
}

test('migration counts linked titles and copies only stored blobs in bounded chunks',async()=>{
  const {events,files,error,linked}=await transfer();
  assert.equal(error,'');
  assert.deepEqual(events,[[1,2,true],[2,2,false]]);
  assert.ok(!files.has('folder.0'));
  assert.equal(files.get('copied.0').length,410000);
  const catalog=JSON.parse(files.get('library.json'));
  assert.deepEqual(catalog.books[0].folderFile,linked.folderFile);
  assert.equal(catalog.books[0].time,19.2);
  assert.deepEqual(JSON.parse(files.get('folder.record')).transcript,linked.transcript);
  assert.deepEqual(JSON.parse(files.get('copied.record')).marks,{'3:9':true});
  assert.equal(catalog.books[1].pageOffset,9);
});
test('failed local copies leave the previous database intact and never commit the catalog',async()=>{
  const {files,error,linked}=await transfer(true);
  assert.equal(error,'No space');
  assert.ok(!files.has('library.json'));
  assert.equal(linked.transcript[0].text,'fixture');
});

// Read-only export from the previous Android origin, one record and 192 KiB
// of binary data at a time. Never modify the IndexedDB stores on failure.
(async () => {
  const sink=window.Upgrade;
  function check(error){if(error)throw new Error(error);}
  const request = req => new Promise((ok,fail)=>{
    req.onsuccess=()=>ok(req.result);
    req.onerror=()=>fail(req.error);
  });
  const read = key => JSON.parse(localStorage.getItem(key) || 'null');
  async function write(name,data){
    const blob=data instanceof Blob?data:new Blob([JSON.stringify(data)]);
    check(sink.begin(name,blob.size));
    for(let i=0;i<blob.size;i+=196608){
      const encoded=await new Promise((ok,fail)=>{
        const reader=new FileReader();
        reader.onload=()=>ok(reader.result.split(',')[1]);
        reader.onerror=()=>fail(reader.error);
        reader.readAsDataURL(blob.slice(i,i+196608));
      });
      check(sink.chunk(encoded));
    }
    check(sink.end());
  }
  const database = await request(indexedDB.open('alessandria'));
  const all = database.objectStoreNames.contains('books')
    ? await request(database.transaction('books').objectStore('books').getAllKeys()) : [];
  const get=(store,id)=>request(database.transaction(store).objectStore(store).get(id));
  const prefs=read('settings')??{};
  delete prefs.token;
  delete prefs.endpoint;
  const catalog={prefs,books:[],folders:read('folderSources')??[],hidden:read('removedFolderSources')??[],
    last:localStorage.lastBook,tags:(read('tagIcons')??[]).map(x=>x[1]),history:read('activityHistory')??[]};
  for (const [i,id] of all.entries()){
    const b=await get('books',id);
    sink.progress(i+1,all.length,!!b.folderFile);
    // Linked books resolve through the original tree grant. An older
    // cached blob for the same ID must not be copied during migration.
    const file=b.folderFile?null:await get('files',id);
    const state={};
    for(const key of ['edits','marks','ink','transcript','continuousTranscript','ebookLink','recognizedClips']) {
      if(b[key]!=null)state[key]=b[key];
      delete b[key];
    }
    if(b.kind==='audio')b.time=(await get('files',['audio-position',id]))?.time??b.time??0;
    b.link=state.ebookLink?.bookId;
    if(b.cover instanceof Blob){await write(id+'.cover',b.cover);b.cover=1;}
    if(file?.pageOrder){
      let n=0;
      for(const index of file.pageOrder)await write(id+'.'+n++,(await get('files',id+':'+index)).blob);
      b.parts=n;
    }else{
      let n=0;
      for(const blob of file?.files??[])await write(id+'.'+n++,blob);
      b.parts=n;
    }
    await write(id+'.record',state);
    catalog.books.push(b);
  }
  database.close();
  await write('library.json',catalog);
  sink.complete('');
})().catch(error=>window.Upgrade.complete(error.message||String(error)));

import { read, find } from 'cfb';

const bytes = new TextDecoder('windows-1252');
const unicode = new TextDecoder('utf-16le');
const view = data => new DataView(data.buffer, data.byteOffset, data.byteLength);
function stream(file, name) {
  const data = find(file, name)?.content;
  if (!data) throw new Error('Missing Office stream: ' + name);
  return new Uint8Array(data);
}
function wordText(file) {
  const word = stream(file, 'WordDocument');
  const fib = view(word);
  const flags = fib.getUint16(10,true);
  if (flags & 0x8100) throw new Error('Password-protected Word documents cannot be opened.');
  const table = stream(file, flags & 0x200 ? '1Table' : '0Table');
  const fields = view(table);
  // Word 97–2003 FIB: the CLX describes the pieces in logical character order.
  const length = fib.getUint32(76,true);
  let pos = fib.getUint32(418,true);
  const end = pos + fib.getUint32(422,true);
  if (end > table.length) throw new Error('Invalid Word piece table.');
  while (pos < end && table[pos] === 1) pos += 3 + fields.getUint16(pos + 1,true);
  if (table[pos] !== 2) throw new Error('Unsupported Word document structure.');
  const size = fields.getUint32(pos + 1,true);
  const count = (size - 4) / 12;
  pos += 5;
  if (!Number.isInteger(count) || count < 0 || pos + size > end) throw new Error('Invalid Word text pieces.');
  const chunks = [];
  for (let i=0; i<count; i++) {
    const first = fields.getUint32(pos + 4*i,true);
    if (first >= length) break;
    const last = Math.min(length, fields.getUint32(pos + 4*i + 4,true));
    const offset = fields.getUint32(pos + 4*(count+1) + 8*i + 2,true);
    const compressed = Boolean(offset & 0x40000000);
    const start = (offset & 0x3fffffff) / (compressed ? 2 : 1);
    const stop = start + (last-first)*(compressed ? 1 : 2);
    if (last < first || stop > word.length) throw new Error('Invalid Word text offset.');
    chunks.push((compressed ? bytes : unicode).decode(word.subarray(start,stop)));
  }
  return chunks.join('').replace(/[\r\v\f]/g,'\n').replace(/\x07/g,'\t').replace(/[\x00-\x08\x0e-\x1f]/g,'');
}
function slides(file) {
  const data = stream(file,'PowerPoint Document');
  const fields = view(data);
  function* records(start,end) {
    for (let at=start; at+8<=end;) {
      const flags = fields.getUint16(at,true);
      const type = fields.getUint16(at+2,true);
      const body = at+8;
      const next = body + fields.getUint32(at+4,true);
      if (next>end) throw new Error('Invalid PowerPoint record.');
      yield {type,instance:flags>>>4,container:(flags&15)===15,body,end:next};
      at = next;
    }
  }
  const offsets = new Map();
  let document;
  for (const record of records(0,data.length)) {
    if (record.type === 1000) document = record;
    if (record.type === 6002 || record.type === 6001) {
      for (let at=record.body; at+4<=record.end;) {
        const run=fields.getUint32(at,true);
        at+=4;
        const count=run>>>20;
        if (at+4*count>record.end) throw new Error('Invalid slide directory.');
        for(let i=0;i<count;i++,at+=4) offsets.set((run&0xfffff)+i,fields.getUint32(at,true));
      }
    }
  }
  if (!document) throw new Error('Unsupported or encrypted PowerPoint presentation.');
  const list = [...records(document.body,document.end)].find(r=>r.type===4080 && r.instance===0);
  const pages=[];
  let page;
  function collect(record, lines, depth=0) {
    if (depth>32) throw new Error('PowerPoint record nesting is too deep.');
    if (record.type===4000 || record.type===4008) {
      const text=(record.type===4000?unicode:bytes).decode(data.subarray(record.body,record.end)).replace(/\r/g,'\n');
      if(text.trim()) lines.push(text);
    } else if(record.container) {
      for(const child of records(record.body,record.end)) collect(child,lines,depth+1);
    }
  }
  if(list) for(const record of records(list.body,list.end)) {
    if(record.type===1011) {
      page={id:fields.getUint32(record.body,true),lines:[]};
      pages.push(page);
    } else if(page) collect(record,page.lines);
  }
  return pages.map(({id,lines})=>{
    if(offsets.has(id)) {
      const slide=records(offsets.get(id),data.length).next().value;
      if(slide?.type===1006) collect(slide,lines);
    }
    return {text:lines.join('\n\n')};
  });
}
export async function legacyPages(format,blob) {
  if(blob.size>128*1024*1024) throw new Error('This binary Office file exceeds the 128 MiB reader limit.');
  const file=read(new Uint8Array(await blob.arrayBuffer()),{type:'array'});
  const pages=format==='doc' ? [{text:wordText(file)}] : slides(file);
  if(!pages.some(page=>page.text.trim())) throw new Error('This file contains no readable text.');
  return pages;
}

// An older import may have omitted entire runs of EPUB content. Relocate
// anchors using the saved text, before the newly paginated reader can save.
export function rebaseEpub(book, oldPages, pages, links = []) {
  if (oldPages.length === pages.length && pages.every((p,i) => p.text === oldPages[i].text)) return [];
  function index(list, edits = {}) {
    const starts = [];
    let length = 0;
    const value = list.map((p,i) => {
      starts.push(length);
      const text = edits[i] ?? p.text ?? '';
      length += text.length + 2;
      return text;
    }).join('\n\n');
    return {starts,value};
  }
  const old = index(oldPages,book.edits);
  const edits = {};
  // Never apply a saved replacement to a different passage. Keep the legacy
  // layout for this title if an edited section was split or changed.
  for (const [section,value] of Object.entries(book.edits)) {
    const original = oldPages[section]?.text;
    if (original === undefined) return null;
    const candidates = pages.flatMap((p,i) => p.text === original ? [i] : []);
    if (candidates.length !== 1) return null;
    edits[candidates[0]] = value;
  }
  const fresh = index(pages,edits);
  const anchors = new Map();
  let unresolved = false;
  const spans = [];
  let cursor = 0;
  for (const match of old.value.matchAll(/[^\n]+/g)) {
    const pos = fresh.value.indexOf(match[0],cursor);
    if (pos < 0) continue;
    spans.push({start:match.index,end:match.index+match[0].length,delta:pos-match.index});
    cursor = pos+match[0].length;
  }
  function globalOffset(offset) {
    let low = 0, high = spans.length;
    while (low < high) {
      const mid = (low+high) >>> 1;
      if (spans[mid].end <= offset) low = mid+1;
      else high = mid;
    }
    if (spans[low]?.start <= offset) return offset + spans[low].delta;
    if (anchors.has(offset)) return anchors.get(offset);
    for (const n of [56,24,10]) {
      for (const begin of [offset,Math.max(0,offset-n)]) {
        const sample = old.value.slice(begin,begin+n);
        if (!sample.trim()) continue;
        const pos = fresh.value.indexOf(sample);
        if (pos < 0 || fresh.value.indexOf(sample,pos+1) >= 0) continue;
        const next = pos + offset-begin;
        anchors.set(offset,next);
        return next;
      }
    }
    if (offset === old.value.length) return fresh.value.length;
    // Whitespace between runs belongs to the preceding anchor. A word with
    // no reliable match must keep its original layout and timestamps.
    const before = spans[low-1];
    if (before && !old.value.slice(before.end,offset+1).trim()) return before.end+before.delta;
    unresolved = true;
    return offset;
  }
  function locate(page,offset = 0) {
    if (!oldPages[page]?.text) {
      const images = pages.flatMap((p,i) => p.image ? [i] : []);
      return [images[oldPages.slice(0,page).filter(p => p.image).length] ?? page,offset];
    }
    const next = globalOffset(old.starts[page]+offset);
    let lo = 0, hi = pages.length;
    while (lo+1 < hi) {
      const mid = (lo+hi) >>> 1;
      if (fresh.starts[mid] <= next) lo = mid;
      else hi = mid;
    }
    return [lo,Math.max(0,next-fresh.starts[lo])];
  }
  const marks = {}, ink = {};
  for (const key of Object.keys(book.marks)) {
    const [page,offset] = locate(...key.split(':').map(Number));
    marks[offset ? page+':'+offset : page] = true;
  }
  for (const [section, strokes] of Object.entries(book.ink)) {
    for (const stroke of strokes) {
      const [page,anchor] = locate(+section,stroke.anchor ?? stroke.ranges?.[0]?.[0] ?? 0);
      const copy = {...stroke};
      if (stroke.anchor !== undefined) copy.anchor = anchor;
      for (const name of ['ranges','erasedRanges']) if (stroke[name]) {
        copy[name] = [];
        for (const [a,b] of stroke[name]) {
          const [p,start] = locate(+section,a);
          const [q,last] = locate(+section,b-1);
          if (p !== page || q !== page || last < start || last-start !== b-a-1) return null;
          copy[name].push([start,last+1]);
        }
      }
      (ink[page] ??= []).push(copy);
    }
  }
  const [page,pageOffset] = locate(book.page,book.pageOffset);
  if (unresolved) return null;
  const pending = new Map();
  // Repair windows are ordered. Reuse an anchor shift for its entire word.
  for (const audio of links) {
    const link = audio.ebookLink;
    const shift = cue => {
      const word = old.value.slice(cue.offset,cue.endOffset);
      if (!word) return;
      const offset = globalOffset(cue.offset);
      if (!fresh.value.startsWith(word,offset)) { unresolved = true; return; }
      pending.set(cue, {offset,endOffset:offset+word.length});
    };
    for (const window of link.repairWindows ?? []) window.cues.forEach(shift);
    for (const cue of link.spokenWordCorrections ?? []) shift(cue);
    for (const cue of link.omissions ?? []) shift(cue);
    for (const passage of link.passages ?? []) {
      if (Number.isInteger(passage.offset)) pending.set(passage,{offset:globalOffset(passage.offset)});
    }
  }
  if (unresolved) return null;
  Object.assign(book,{page,pageOffset,marks,ink,edits});
  for (const [cue, change] of pending) Object.assign(cue, change);
  return links;
}

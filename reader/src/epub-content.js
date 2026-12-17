// Group inline runs between block elements. Selecting every paragraph and
// list item independently both loses orphan text and duplicates nested prose.
const block = 'address,article,aside,blockquote,body,caption,dd,div,dl,dt,figcaption,figure,footer,h1,h2,h3,h4,h5,h6,header,li,main,ol,p,pre,section,td,th,table,tbody,thead,tfoot,tr,ul,verse,stanza,v';
const verse = /(?:^|[\s_-])(?:verse|poem|poetry|stanza|verso|poesia|strofa|linegroup)(?:$|[\s_-]|\d)/i;
export const noteTarget = new WeakMap();
export const verseBlocks = new WeakSet();

export function chapterBlocks(doc, breaks, styledBlocks = new Set()) {
  const result = [];
  let pending = false;
  function collect(root, isVerse) {
    isVerse ||= root.matches('pre,verse,v,stanza') || verse.test(
      [root.getAttribute('epub:type'), root.className,root.getAttribute('role')].join(' '));
    if (breaks.has(root)) pending = true;
    const children = [...root.childNodes];
    let inline = [];
    function flush() {
      if (!inline.length) return;
      const group = inline;
      inline = [];
      if (!group.some(n => n.textContent.trim())) return;
      let node = root;
      if (group.length !== children.length) {
        node = doc.createElement('span');
        group[0].before(node);
        node.append(...group);
      }
      if (isVerse) verseBlocks.add(node);
      if (pending) breaks.add(node);
      pending = false;
      result.push(node);
    }
    for (const child of children) {
      if (child.nodeType === 1 && child.matches('img,image')) {
        flush();
        result.push(child);
      } else if (child.nodeType === 1 && (child.matches(block) || styledBlocks.has(child)
          || child.matches('span.line,span.verse,span.verso') || child.querySelector(block + ',img,image'))) {
        flush();
        collect(child, isVerse);
      } else inline.push(child);
    }
    flush();
  }
  for (const br of doc.querySelectorAll('br')) {
    const newline = doc.createElement('span');
    newline.className = 'epub-newline';
    newline.textContent = '\n';
    br.replaceWith(newline);
  }
  collect(doc.body, false);
  return result;
}

// Resolve internal note references against archive entries only. Retain plain
// text, never publisher HTML or the entire parsed chapter, in the render runs.
export async function collectNotes(doc, path, read, resolve) {
  const targets = new Map();
  for (const anchor of doc.querySelectorAll('a[href*="#"]')) {
    const href = anchor.getAttribute('href');
    const [file, fragment] = href.split('#');
    if (!fragment || /^(?:[a-z]+:|\/\/)/i.test(file)) continue;
    const name = file ? resolve(path,file) : path;
    if (!name) continue;
    const explicit = anchor.matches('[epub\\:type~="noteref"],[role="doc-noteref"],sup a') ||
      anchor.querySelector('sup') || /(?:^|[-_])(?:footnote|endnote|note|fn|nt|nota)/i.test(fragment);
    if (!explicit && name !== path) continue;
    let refs = targets.get(name);
    if (!refs) targets.set(name, refs = []);
    refs.push({anchor,fragment,explicit});
  }
  for (const [file, refs] of targets) {
    const source = file === path ? doc : await read(file);
    if (!source) continue;
    for (const {anchor,fragment,explicit} of refs) {
      let id;
      try { id = decodeURIComponent(fragment); } catch { continue; }
      const target = source.getElementById(id) || source.getElementsByName(id)[0];
      if (!target) continue;
      const note = target.closest('aside,li,[epub\\:type~="footnote"],[epub\\:type~="endnote"],[role="doc-footnote"],[role="doc-endnote"]');
      if (!note && !explicit) continue;
      const container = note || (target.matches('a,span,sup') ? target.closest('p,div,dd') : target) || target;
      const copy = container.cloneNode(true);
      copy.querySelectorAll('script,style,template,[role=doc-backlink], [epub\\:type~="backlink"]').forEach(n => n.remove());
      copy.querySelectorAll('p,br,div').forEach(n => n.after('\n'));
      const text = copy.textContent.trim();
      if (text) noteTarget.set(anchor, text);
    }
  }
}

import { BlobReader, ZipReader } from '@zip.js/zip.js/lib/zip-core.js';

const archiveLimit = 512 * 1024 * 1024;
const comicLimit = 1024 * 1024 * 1024;
export const extension = name => name.split('.').pop().toLowerCase();
export const titleOf = name => name.replace(/\.[^.]+$/, '');
export const parentPath = path => path.split('/').slice(0, -1).join('/');
const images = new Set(['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif', 'bmp']);
const audio = new Set(['mp3', 'm4a', 'm4b', 'aac', 'ogg', 'opus', 'wav', 'flac']);
const text = new Set(['txt', 'md', 'fb2', 'html', 'htm']);
const otherDocumentFormats = new Set(['azw', 'azw3', 'djv', 'djvu', 'doc', 'docx', 'fb3', 'kf8', 'mobi', 'odt', 'pdb', 'prc', 'rtf', 'xps']);
const imageMime = { jpg: 'jpeg', jpeg: 'jpeg' };
export const isImage = name => images.has(extension(name));
export const imageBlob = (name, blob) => new Blob([blob], { type: 'image/' + (imageMime[extension(name)] || extension(name)) });
export const kindOf = (name, mime) => {
  const media = mime?.split(';', 1)[0].trim().toLowerCase();
  const ext = extension(name);
  if (audio.has(ext)) return 'audio';
  if (text.has(ext)) return 'text';
  if (ext === 'pdf' || ext === 'epub') return ext;
  if (['zip', 'cbz', 'cbr', 'rar'].includes(ext)) return 'archive';
  if (images.has(ext)) return 'manga';
  if (media === 'application/epub+zip') return 'epub';
  if (['application/vnd.comicbook+zip', 'application/vnd.comicbook-rar', 'application/vnd.rar'].includes(media)) return 'archive';
  if (media === 'application/pdf') return 'pdf';
  if (media === 'text/plain' || media === 'text/html' || media === 'text/markdown') return 'text';
  if (media?.startsWith('audio/')) return 'audio';
  return '';
};
export function isDocumentFile(name, mime) {
  const kind = kindOf(name, mime);
  return kind ? kind !== 'manga' : otherDocumentFormats.has(extension(name));
}
export function isCoverFile(name) {
  const stem = titleOf(name.split('/').at(-1)).toLowerCase().replace(/[\s_()\-]+/g, '');
  return /^(?:(?:front|back)?cover(?:front|back|\d+)?|folder|thumbnail|poster|jacket)$/.test(stem);
}

export async function readZip(blob) {
  const zip = new ZipReader(new BlobReader(blob), { useWebWorkers: false, checkCrc32: true });
  const entries = new Map();
  let count = 0;
  try {
    for await (const entry of zip.getEntriesGenerator()) {
      if (++count > 20000) throw new Error('ZIP has too many entries.');
      const name = entry.filename.replaceAll('\\', '/').replace(/^(?:\.\/)+/, '');
      if (entry.directory || name.startsWith('__MACOSX/')) continue;
      entries.set(name, async (limit = archiveLimit) => {
        if (entry.encrypted) throw new Error('Password-protected ZIP entry.');
        if (entry.uncompressedSize > limit) throw new Error('ZIP entry exceeds its size limit.');
        const chunks = [];
        let length = 0;
        await entry.getData(new WritableStream({
          write(chunk) {
            length += chunk.byteLength;
            if (length > entry.uncompressedSize) throw new Error('ZIP entry exceeds its declared size.');
            chunks.push(chunk);
          },
        }));
        if (length !== entry.uncompressedSize) throw new Error('Invalid ZIP entry size.');
        return new Blob(chunks);
      });
    }
  } finally {
    await zip.close();
  }
  return entries;
}

async function isRar(blob) {
  const header = new Uint8Array(await blob.slice(0, 7).arrayBuffer());
  return [0x52, 0x61, 0x72, 0x21, 0x1a, 0x07].every((byte, index) => header[index] === byte)
    && (header[6] === 0 || header[6] === 1);
}

async function* rarPages(blob, signal, mode, selection) {
  const worker = new Worker(new URL('./rar-worker.js', import.meta.url), { type: 'module' });
  function receive(message) {
    return new Promise((resolve, reject) => {
      signal?.throwIfAborted();
      const abort = () => reject(signal.reason);
      signal?.addEventListener('abort', abort, { once: true });
      worker.onmessage = ({ data }) => {
        signal?.removeEventListener('abort', abort);
        if (data.error) reject(new Error(data.error));
        else resolve(data);
      };
      worker.onerror = event => {
        signal?.removeEventListener('abort', abort);
        reject(new Error(event.message || 'Could not start the RAR decoder.'));
      };
      worker.postMessage(message);
    });
  }
  try {
    const source = blob.url ? { url: blob.url, size: blob.size } : blob;
    let result = await receive({ source, limit: comicLimit, extensions: images, mode, selection });
    if (result.names) {
      yield result.names;
      return;
    }
    while (result.page) {
      const { name, chunks } = result.page;
      yield { name, blob: new Blob(chunks, { type: 'image/' + (imageMime[extension(name)] || extension(name)) }) };
      result = await receive('next');
    }
  } finally {
    worker.terminate();
  }
}

const natural = new Intl.Collator(undefined, { numeric: true });

export async function comicPageSources(blob, signal) {
  if (await isRar(blob)) {
    const catalog = rarPages(blob, signal, 'list');
    let names;
    try { ({ value: names } = await catalog.next()); }
    finally { await catalog.return(); }
    return names.sort(natural.compare).map(name => ({
      async loadImage() {
        const pages = rarPages(blob, signal, 'extract', name);
        try {
          const { value } = await pages.next();
          return value?.blob;
        } finally { await pages.return(); }
      },
    }));
  }
  const entries = await readZip(blob);
  return [...entries.keys()].filter(isImage).sort(natural.compare).map(name => ({
    loadImage: async () => imageBlob(name, await entries.get(name)(comicLimit)),
  }));
}
export async function* importItems(name, blob, { maxDepth, mime, signal, skipped = () => {} }, depth = 0,
  budget = { remaining: archiveLimit }, archivePath = []) {
  signal?.throwIfAborted();
  const kind = kindOf(name, mime || blob.type);
  if (!kind) return;
  if (kind !== 'archive') {
    yield { kind, title: titleOf(name), filename: name, files: [blob], archivePath, imageOnly: kind === 'manga' };
    return;
  }
  if (await isRar(blob)) {
    yield { kind: 'manga', title: titleOf(name), filename: name,
      images: rarPages(blob, signal), archivePath, imageOnly: false };
    return;
  }
  const comic = ['cbz', 'cbr'].includes(extension(name));
  const entries = await readZip(blob);
  const extract = async key => {
    const data = await entries.get(key)(budget.remaining);
    budget.remaining -= data.size;
    return data;
  };
  const epubContainer = 'META-INF/container.xml';
  if (entries.has(epubContainer)) {
    const metadata = await entries.get(epubContainer)(256 * 1024).catch(() => null);
    const container = metadata && parse(await metadata.text());
    const packagePath = container?.querySelector('rootfile')?.getAttribute('full-path');
    if (packagePath && entries.has(packagePath)) {
      yield { kind: 'epub', title: titleOf(name), filename: name, files: [blob], archivePath: [...archivePath, epubContainer] };
      return;
    }
  }
  const imageGroups = new Map();
  const bookPaths = new Set();
  for (const key of [...entries.keys()].sort(natural.compare)) {
    signal?.throwIfAborted();
    const filename = key.split('/').pop();
    const type = kindOf(filename);
    if (isDocumentFile(filename)) bookPaths.add(parentPath(key));
    if (type === 'manga') {
      const dir = parentPath(key);
      if (!imageGroups.has(dir)) imageGroups.set(dir, []);
      imageGroups.get(dir).push(key);
    } else if (type || isDocumentFile(filename)) {
      const member = [...archivePath, key];
      if (!type || (type === 'archive' && depth >= maxDepth)) {
        skipped(member, !type ? 'unsupported format' : 'nested ZIP depth limit');
        continue;
      }
      try {
        yield* importItems(filename, await extract(key), { maxDepth, signal, skipped }, depth + 1, budget, member);
      } catch (error) {
        signal?.throwIfAborted();
        skipped(member, error.message);
      }
    }
  }
  const imageKeys = [...imageGroups]
    .filter(([dir, keys]) => comic || !bookPaths.size
      || (!keys.every(isCoverFile) && (keys.length > 1 || !bookPaths.has(dir))))
    .flatMap(([, keys]) => keys).sort(natural.compare);
  const imageOnly = imageKeys.length === 1 && !comic;
  if (!imageKeys.length || (imageOnly && isCoverFile(imageKeys[0]))) return;
  async function* unzipImages() {
    let imageBytes = comicLimit;
    for (const key of imageKeys) {
      signal?.throwIfAborted();
      const data = comic ? await entries.get(key)(imageBytes) : await extract(key);
      imageBytes -= data.size;
      yield { name: key, blob: imageBlob(key, data) };
    }
  }
  yield { kind: 'manga', title: titleOf(name), filename: name, images: unzipImages(), archivePath, imageOnly };
}

const parser = new DOMParser();
const parse = (value, type = 'application/xml') => parser.parseFromString(value, type);
const resolveEntry = (base, part) => {
  try {
    const url = new URL(part, 'https://epub.invalid/' + base.split('/').map(encodeURIComponent).join('/'));
    if (url.origin === 'https://epub.invalid') return decodeURIComponent(url.pathname.slice(1));
  } catch { /* Ignore invalid resource references. */ }
};

function epubStyles(block, offset) {
  const styles = [];
  const walker = document.createTreeWalker(block, NodeFilter.SHOW_TEXT);
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const parent = node.parentElement;
    const classes = [];
    if (parent.closest('h1,h2,h3,h4,h5,h6')) classes.push('epub-heading');
    else if (parent.closest('b,strong')) classes.push('epub-bold');
    if (parent.closest('i,em,cite,blockquote')) classes.push('epub-emphasis');
    if (parent.closest('code,pre')) classes.push('epub-code');
    const end = offset + node.length;
    if (classes.length) {
      const className = classes.join(' ');
      const last = styles.at(-1);
      if (last?.end === offset && last.className === className) last.end = end;
      else styles.push({ start: offset, end, className });
    }
    offset = end;
  }
  return styles;
}
const textBlocks = document => {
  document.querySelectorAll('script, style, svg, nav, template').forEach(node => node.remove());
  const root = document.body || document.documentElement;
  const blocks = [...root.querySelectorAll('p, h1, h2, h3, h4, li, pre, subtitle, text-author')];
  return blocks.length ? blocks.map(node => node.textContent.trim()).filter(Boolean) : [root.textContent.trim()];
};

export async function epubCover(blob) {
  const entries = await readZip(blob);
  const container = entries.get('META-INF/container.xml');
  if (!container) return;
  const document = parse(await (await container(256 * 1024)).text());
  const path = document.querySelector('rootfile')?.getAttribute('full-path');
  const packageEntry = entries.get(path);
  if (!packageEntry) return;
  const metadata = parse(await (await packageEntry(8 * 1024 * 1024)).text());
  const id = metadata.querySelector('meta[name="cover"]')?.getAttribute('content');
  const item = [...metadata.querySelectorAll('manifest > item')].find(item =>
    item.getAttribute('properties')?.split(/\s+/).includes('cover-image') || (id && item.getAttribute('id') === id));
  const href = item?.getAttribute('href');
  if (!href) return;
  const image = entries.get(resolveEntry(path, href));
  const mime = item.getAttribute('media-type');
  if (!image || !mime?.startsWith('image/')) return;
  const blobCover = await image(24 * 1024 * 1024);
  return blobCover.slice(0, blobCover.size, mime);
}

export async function epubPages(blob, countOnly = false) {
  const entries = await readZip(blob);
  const read = async name => {
    if (!entries.has(name)) throw new Error('Missing EPUB entry: ' + name);
    return (await entries.get(name)(16 * 1024 * 1024)).text();
  };
  const container = parse(await read('META-INF/container.xml'));
  const packagePath = container.querySelector('rootfile')?.getAttribute('full-path');
  if (!packagePath) throw new Error('Missing EPUB package.');
  const book = parse(await read(packagePath));
  const manifest = new Map([...book.querySelectorAll('manifest > item')].map(node =>
    [node.getAttribute('id'), node.getAttribute('href')]));
  const imageTypes = new Map([...book.querySelectorAll('manifest > item')].flatMap(node => {
    const href = node.getAttribute('href');
    const type = node.getAttribute('media-type');
    return href && /^image\//i.test(type) ? [[resolveEntry(packagePath, href), type]] : [];
  }));
  const pages = [];
  let count = 0;
  for (const chapter of book.querySelectorAll('spine > itemref')) {
    const href = manifest.get(chapter.getAttribute('idref'));
    if (!href) continue;
    const path = resolveEntry(packagePath, href);
    const document = parse(await read(path), 'text/html');
    const chapterPages = [];
    let paragraphs = [];
    let styles = [];
    let length = 0;
    let rawLength = 0;
    const flush = () => {
      if (paragraphs.length) chapterPages.push({ text: paragraphs.join('\n\n'), styles });
      paragraphs = [];
      styles = [];
      length = 0;
      rawLength = 0;
    };
    document.querySelectorAll('script, style, nav, template').forEach(node => node.remove());
    const blocks = [...document.body.querySelectorAll('p, h1, h2, h3, h4, li, pre, img, image')];
    if (countOnly) {
      let sectionCount = 0;
      for (const node of blocks) {
        if (node.matches('img,image')) {
          const src = node.getAttribute('src') || node.getAttribute('href') || node.getAttribute('xlink:href');
          const pathToImage = src && resolveEntry(path, src);
          if (pathToImage && entries.has(pathToImage) && (imageTypes.has(pathToImage) || isImage(pathToImage))) {
            sectionCount += rawLength ? 2 : 1;
            rawLength = 0;
          }
        } else if (node.textContent.trim()) {
          rawLength += node.textContent.length;
          if (rawLength >= 3500) { sectionCount++; rawLength = 0; }
        }
      }
      count += Math.max(1, sectionCount + Number(rawLength > 0));
      continue;
    }
    for (const node of blocks) {
      const source = node.getAttribute('src') || node.getAttribute('href') || node.getAttribute('xlink:href');
      if (source && ['IMG', 'image'].includes(node.tagName)) {
        const imagePath = resolveEntry(path, source);
        if (entries.has(imagePath) && (isImage(imagePath) || imageTypes.has(imagePath))) {
          const asset = await entries.get(imagePath)(32 * 1024 * 1024).catch(() => null);
          if (asset) {
            flush();
            const type = imageTypes.get(imagePath);
            const image = type ? asset.slice(0, asset.size, type) : imageBlob(imagePath, asset);
            chapterPages.push({ image, alt: node.getAttribute('alt') || node.closest('svg')?.querySelector('title')?.textContent });
          }
        }
      } else if (node.textContent.trim()) {
        const raw = node.textContent;
        const value = raw.trim();
        const start = paragraphs.length ? length + 2 : 0;
        for (const run of epubStyles(node, start - (raw.length - raw.trimStart().length))) {
          run.start = Math.max(start, run.start);
          run.end = Math.min(start + value.length, run.end);
          if (run.start < run.end) styles.push(run);
        }
        paragraphs.push(value);
        // Keep section boundaries stable for stored positions, edits and highlights.
        length = start + value.length;
        rawLength += raw.length;
        if (rawLength >= 3500) flush();
      }
    }
    flush();
    pages.push(...(chapterPages.length ? chapterPages : [{ text: textBlocks(document).join('\n\n') }]));
  }
  if (countOnly) return count;
  if (!pages.length) throw new Error('This EPUB has no readable chapters.');
  return pages;
}

export async function plainPages(name, blob) {
  const content = await blob.text();
  const ext = extension(name);
  const value = ext === 'fb2' ? textBlocks(parse(content)).join('\n\n')
    : ['html', 'htm'].includes(ext) || blob.type.split(';', 1)[0] === 'text/html'
      ? textBlocks(parse(content, 'text/html')).join('\n\n') : content;
  return (value.match(/[\s\S]{1,3500}(?:\s|$)|[\s\S]{1,3500}/gu) || ['']).map(text => ({ text }));
}

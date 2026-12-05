import { kindOf, comicPageSources } from './formats.js';

export function folderFile(entry, signal, rangeOnly = false) {
  const copy = async () => {
    const response = await fetch(entry.url, { signal });
    if (!response.ok) throw new Error('The folder file is unavailable. Reopen or rescan its folder.');
    const blob = await response.blob();
    return blob.slice(0, blob.size, entry.type || 'application/octet-stream');
  };
  if (entry.size <= 0 || (!rangeOnly && !['archive', 'epub'].includes(kindOf(entry.name, entry.type)))) return copy();
  const readRange = async (start, end) => {
    const url = new URL(entry.url, location.href);
    url.searchParams.set('start', start);
    url.searchParams.set('end', end);
    const response = await fetch(url, { signal });
    if (!response.ok) throw new Error('Could not read the selected archive. Reopen or rescan its folder.');
    const data = await response.arrayBuffer();
    if (data.byteLength !== end - start) throw new Error('Incomplete archive data. Rescan its folder.');
    return data;
  };
  return {
    url: entry.url, size: entry.size, copy,
    arrayBuffer: () => readRange(0, entry.size),
    slice: (start, end) => ({ arrayBuffer: () => readRange(start, end) }),
  };
}

export async function openFolderBook(book, signal) {
  const { tree, documentId, size, type, images } = book.folderFile;
  if (images) return { sources: images.map(image => ({
    loadImage: () => folderFile({ ...image, url: folderDocumentUrl({ tree, documentId: image.documentId }) }, signal),
  })) };
  const source = await folderFile({ name: book.filename, type, size, url: folderDocumentUrl({ tree, documentId }) }, signal);
  if (book.kind !== 'manga') return { files: [source] };
  const pages = await comicPageSources(source, signal);
  const cache = new Map();
  return { sources: pages.map((page, index) => ({
    loadImage() {
      let item = cache.get(index);
      if (!item) item = page.loadImage().catch(error => { cache.delete(index); throw error; });
      cache.delete(index);
      cache.set(index, item);
      if (cache.size > 4) cache.delete(cache.keys().next().value);
      return item;
    },
  })) };
}

export function folderDocumentUrl({ tree, documentId }) {
  return '/folder-import/document?' + new URLSearchParams({ tree, document: documentId });
}

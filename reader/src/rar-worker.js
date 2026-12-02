import { Extractor } from 'node-unrar-js/esm/js/Extractor.js';
import { getUnrar } from 'node-unrar-js/esm/js/unrar.singleton.js';
import wasmUrl from 'node-unrar-js/esm/js/unrar.wasm?url';

// The decoder expects synchronous file operations. Read bounded slices in the
// worker so even large comics don't need an archive-sized ArrayBuffer.
class ComicExtractor extends Extractor {
  constructor(unrar, source, limit, listing) {
    super(unrar);
    this._filePath = 'comic.rar';
    this.source = source;
    this.limit = limit;
    this.readAhead = listing ? 32 * 1024 : 1024 * 1024;
    this.reader = new FileReaderSync();
  }

  open(name) {
    if (name !== this._filePath) return 0;
    this.position = 0;
    return 1;
  }

  create() {
    this.chunks = [];
    return 2;
  }

  closeFile() {}

  readRange(start, end) {
    end = Math.min(end, this.source.size);
    if (this.source instanceof Blob) return this.reader.readAsArrayBuffer(this.source.slice(start, end));
    const url = new URL(this.source.url, self.location.href);
    url.searchParams.set('start', start);
    url.searchParams.set('end', end);
    const request = new XMLHttpRequest();
    request.open('GET', url, false);
    request.responseType = 'arraybuffer';
    request.send();
    if (request.status !== 200 || request.response?.byteLength !== end - start) {
      throw new Error('Could not read a range from the selected comic.');
    }
    return request.response;
  }

  read(fd, pointer, size) {
    if (fd !== 1) return -1;
    const start = this.position;
    const end = Math.min(this.source.size, start + size);
    if (start === end) return 0;
    if (!this.cache || start < this.cacheStart || end > this.cacheStart + this.cache.length) {
      this.cacheStart = start;
      this.cache = new Uint8Array(this.readRange(start, Math.max(end, start + this.readAhead)));
    }
    this.unrar.HEAPU8.set(this.cache.subarray(start - this.cacheStart, end - this.cacheStart), pointer);
    this.position = end;
    return end - start;
  }

  write(fd, pointer, size) {
    if (fd !== 2) return false;
    this.limit -= size;
    if (this.limit < 0) throw new Error('RAR comic exceeds its extracted size limit.');
    this.chunks.push(this.unrar.HEAPU8.slice(pointer, pointer + size));
    return true;
  }

  tell(fd) {
    return fd === 1 ? this.position : -1;
  }

  seek(fd, offset, origin) {
    if (fd !== 1) return false;
    const position = origin === 'SET' ? offset : origin === 'CUR' ? this.position + offset : this.source.size - offset;
    if (position < 0 || position > this.source.size) return false;
    this.position = position;
    return true;
  }

  names(extensions) {
    const { arcHeader, fileHeaders } = this.getFileList();
    if (arcHeader.flags.volume) throw new Error('Split RAR comics require a single combined archive.');
    const names = [];
    for (const header of fileHeaders) {
      if (header.flags.directory || !extensions.has(header.name.split('.').at(-1).toLowerCase())) continue;
      if (names.length >= 20000) throw new Error('RAR comic contains too many pages.');
      names.push(header.name);
    }
    return names;
  }

  *images(extensions, selection) {
    let count = 0;
    const { arcHeader, files } = this.extract({
      files: header => {
        if (selection && header.name !== selection) return false;
        const name = header.name.replaceAll('\\', '/');
        if (header.flags.directory || name.startsWith('__MACOSX/') ||
          !extensions.has(name.split('.').at(-1).toLowerCase())) return false;
        if (header.flags.encrypted) throw new Error('Password-protected RAR comic.');
        if (count >= 20000 || header.unpSize > this.limit) throw new Error('RAR comic exceeds its size limit.');
        return true;
      },
    });
    if (arcHeader.flags.volume) throw new Error('Split RAR comics require a single combined archive.');
    for (const { fileHeader } of files) {
      const chunks = this.chunks;
      this.chunks = undefined;
      count++;
      yield { name: fileHeader.name.replaceAll('\\', '/'), chunks };
      if (selection) return;
    }
  }
}

self.onmessage = async ({ data: { source, limit, extensions, mode, selection } }) => {
  try {
    const response = await fetch(wasmUrl);
    if (!response.ok) throw new Error('RAR decoder is unavailable.');
    const unrar = await getUnrar({ wasmBinary: await response.arrayBuffer() });
    const extractor = new ComicExtractor(unrar, source, limit, mode === 'list');
    unrar.extractor = extractor;
    if (mode === 'list') {
      self.postMessage({ names: extractor.names(extensions) });
      return;
    }
    for (const page of extractor.images(extensions, selection)) {
      // Wait until IndexedDB has saved this page before decoding the next.
      await new Promise(resolve => {
        self.onmessage = resolve;
        self.postMessage({ page }, page.chunks.map(chunk => chunk.buffer));
      });
    }
    self.postMessage({ done: true });
  } catch (error) {
    self.postMessage({ error: error.message || 'Could not read the RAR comic.' });
  }
};

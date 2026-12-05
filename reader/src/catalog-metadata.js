import { extension, publicationXml } from './formats.js';

const dc = 'http://purl.org/dc/elements/1.1/';

async function mp3Fields(source) {
  const read = async (start, end) => new Uint8Array(await source.slice(start, end).arrayBuffer());
  const header = await read(0, Math.min(source.size, 10));
  if (header.length < 10 || String.fromCharCode(...header.subarray(0, 3)) !== 'ID3') return {};
  const version = header[3];
  if (![3, 4].includes(version) || header[5] & 0xc0) return {};
  const synchsafe = bytes => bytes.reduce((sum, byte) => sum * 128 + (byte & 127), 0);
  const size = Math.min(synchsafe(header.subarray(6)), source.size - 10, 1024 * 1024);
  const data = await read(10, 10 + size);
  const names = { TIT2: 'title', TPE1: 'author', TALB: 'series', TDRC: 'year', TYER: 'year', TPUB: 'publisher' };
  const fields = {};
  for (let at = 0; at + 10 <= data.length;) {
    const id = String.fromCharCode(...data.subarray(at, at + 4));
    if (!/^[A-Z0-9]{4}$/.test(id)) break;
    const length = version === 4 ? synchsafe(data.subarray(at + 4, at + 8)) :
      new DataView(data.buffer, data.byteOffset + at + 4, 4).getUint32(0);
    const flags = data[at + 9];
    at += 10;
    if (at + length > data.length) break;
    if (names[id] && !flags && length > 1) {
      const enc = ['windows-1252', data[at+1] === 0xfe ? 'utf-16be' : 'utf-16le', 'utf-16be', 'utf-8'][data[at]];
      if (enc) {
        const value = new TextDecoder(enc).decode(data.subarray(at + 1, at + length)).replace(/\0+$/g, '').replaceAll('\0', ', ').trim();
        if (value) fields[names[id]] = names[id] === 'year' ? value.slice(0, 4) : value;
      }
    }
    at += length;
  }
  return fields;
}

export function supportsPublicationMetadata(filename) {
  return ['epub', 'cbz', 'cbr', 'mp3'].includes(extension(filename));
}

export async function publicationMetadata(filename, source, signal) {
  const ext = extension(filename);
  if (ext === 'mp3') return mp3Fields(source);
  const doc = await publicationXml(ext, source, signal);
  if (!doc) return {};
  if (ext === 'epub') {
    const values = tag => [...doc.getElementsByTagNameNS(dc, tag)].map(el => el.textContent.trim()).filter(Boolean);
    const meta = [...doc.getElementsByTagNameNS('*', 'meta')];
    const term = name => {
      const entry = meta.find(node => !node.hasAttribute('refines') &&
        (node.getAttribute('name') === name || node.getAttribute('property') === name));
      return entry?.getAttribute('content') || entry?.textContent.trim();
    };
    const editors = [...doc.getElementsByTagNameNS(dc, 'contributor')].filter(node =>
      node.getAttributeNS('http://www.idpf.org/2007/opf', 'role') === 'edt' ||
      (node.id && meta.some(el => el.getAttribute('refines') === '#' + node.id &&
        el.getAttribute('property') === 'role' && el.textContent.trim() === 'edt')));
    return { series: term('calibre:series'), edition: term('schema:bookEdition'),
      editor: editors.map(node => node.textContent.trim()).filter(Boolean).join(', '), title: values('title')[0], author: values('creator').join(', '), publisher: values('publisher')[0],
      year: values('date').map(v => v.match(/^\d{4}/)?.[0]).find(Boolean),
      isbn: values('identifier').map(v => v.replace(/^urn:isbn:/i, '')).find(v => /^(?:97[89][\d-]{10,14}|\d{9}[\dX])$/i.test(v)) };
  }
  const field = key => doc.querySelector('ComicInfo > ' + key)?.textContent.trim();
  return { title: field('Title'), author: field('Writer'), publisher: field('Publisher'),
    series: field('Series'), edition: field('Format'), year: field('Year') };
}

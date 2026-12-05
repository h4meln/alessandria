import assert from 'node:assert/strict';
import { test } from 'node:test';
import { publicationMetadata, supportsPublicationMetadata } from '../src/catalog-metadata.js';

function tag(version, fields) {
  const frames = Object.entries(fields).map(([id, text]) => {
    const body = Buffer.concat([Buffer.from([3]), Buffer.from(text)]);
    const frame = Buffer.alloc(10);
    frame.write(id);
    if (version === 3) frame.writeUInt32BE(body.length, 4);
    else { frame[6] = body.length >> 7; frame[7] = body.length & 127; }
    return Buffer.concat([frame, body]);
  });
  const content = Buffer.concat(frames), header = Buffer.alloc(10);
  header.write('ID3'); header[3] = version;
  header[8] = content.length >> 7; header[9] = content.length & 127;
  return new Blob([header, content]);
}

test('imports the published title, narrator collection and author from ID3v2.3 and v2.4', async () => {
  for (const version of [3, 4]) {
    const file = tag(version, { TIT2:'Una città', TPE1:'Ada Levi', TALB:'I racconti', TDRC:'2019-03' });
    assert.deepEqual(await publicationMetadata('Disk 1 - Track 4.mp3', file),
      { title:'Una città', author:'Ada Levi', series:'I racconti', year:'2019' });
  }
});
test('leaves an untagged filename alone and bounds reads on a large audiobook', async () => {
  const ranges = [];
  const source = {size:2 ** 31, slice(start, end) { ranges.push([start,end]); return new Blob([new Uint8Array(end-start)]); }};
  assert.deepEqual(await publicationMetadata('Title - Jane Smith.mp3', source), {});
  assert.deepEqual(ranges, [[0,10]]);
  assert.ok(supportsPublicationMetadata('Volume.CBR'));
  assert.equal(supportsPublicationMetadata('Chapter.wav'), false);
});

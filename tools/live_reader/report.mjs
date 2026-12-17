// Pass a log prefix. Only metrics are consumed, never books or audio.
import {readFileSync} from 'node:fs';
const all = process.argv.slice(2);
// Join optional audio references only after the run. The recognizer and
// gesture probe never see these onsets, even for the first page.
const reference = new Map();
if (all[0] === '--onsets') {
  const file = all.splice(0, 2)[1];
  for (const line of readFileSync(file, 'utf8').trim().split(/\r?\n/)) {
    if (!/^\d+,\d+$/.test(line)) throw Error('Expected wordOrdinal,startMs without a header.');
    const [word, ms] = line.split(',').map(Number);
    if (reference.has(word)) throw Error('Duplicate word ordinal in reference.');
    reference.set(word, ms);
  }
}
// Trim only the paired scoring window. Keep full-run RAM and tap statistics.
let afterMs = 0;
if (all[0] === '--paired-after-ms') {
  afterMs = Number(all.splice(0, 2)[1]);
  if (!Number.isSafeInteger(afterMs) || afterMs < 0 || all.length < 2 || !reference.size)
    throw Error('Expected --onsets file --paired-after-ms milliseconds before after.');
}
if(!all.length) throw Error('Expected the prefix of a .log and .mem pair.');
const firstVisits = new Map();
for (const name of all) {
  const events=readFileSync(name+'.log','utf8').split('\n').filter(s=>s.startsWith('LIVETEST ')).map(s=>JSON.parse(s.slice(9)));
  if (reference.size) {
    const count = events.find(e => e.event === 'play')?.words;
    for (const word of reference.keys()) {
      if (!count || word >= count) throw Error('Reference outside the book in this run.');
    }
    for (const e of events) {
      const word = e.event === 'dispatch' ? e.wanted : e.word;
      if (e.reference == null && reference.has(word)) e.reference = reference.get(word);
    }
  }
  const select=type=>events.filter(e=>e.event===type);
  const samples=readFileSync(name+'.mem','utf8').split('\n').filter(s=>s.includes('TOTAL PSS:')).map(line=>({
    available:+line.match(/MemAvailable:\s+(\d+)/)?.[1],
    pss:+line.match(/TOTAL PSS:\s+(\d+)/)?.[1],
    swap:+line.match(/TOTAL SWAP PSS:\s+(\d+)/)?.[1],
  }));
  function stats(list, scale=1){
    const values=list.filter(Number.isFinite).slice().sort((a,b)=>a-b);
    const at=p=>Math.round(values[Math.floor(p*(values.length-1))]/scale);
    return values.length?{n:values.length,min:at(0),median:at(.5),p95:at(.95),max:at(1)}:null;
  }
  const clock=e=>e.wall, start=select('play')[0],end=select('end')[0];
  const frames=select('word').filter(e=>e.busy);
  if (reference.size && all.length > 1) {
    // Repeated visits reflect the adaptive taps, so weight each common word once.
    if (!end || select('ack').length !== select('dispatch').length)
      throw Error('Paired comparisons require complete playback logs.');
    const first = new Map();
    for (const e of frames) {
      if (afterMs && e.wall <= start.wall + afterMs) continue;
      if (!first.has(e.word) && reference.has(e.word))
        first.set(e.word, Math.abs(e.time - reference.get(e.word)));
    }
    firstVisits.set(name, first);
  }
  const taps=select('tap').filter(e=>e.busy);
  const acks=select('ack').filter(e=>e.busy);
  const transitions=frames.filter((e,i)=>i===0||frames[i-1].page!==e.page);
  const markers=select('dispatch').concat(select('review')).map(clock);
  const gaps=frames.flatMap((e,i)=>{
    const prev=frames[i-1];
    if(!prev||markers.some(t=>t>=prev.wall&&t<=e.wall))return [];
    return [e.wall-prev.wall];
  });
  const latency=type=>stats(select(type).filter(e=>e.busy).map(e=>e.delay));
  const firstWord=frames.find(e=>e.verified);
  console.log(JSON.stringify({name,finished:!!end,words:start?.words,
    observedMillis:(end??events.at(-1))?.wall-start?.wall,
    recognizedSeconds:Math.max(...events.map(e=>e.through)),segments:Math.max(...events.map(e=>e.segments)),
    firstRecognizedAtMs:events.find(e=>e.segments>0)?.wall,firstVerifiedAtMs:firstWord?.wall,
    memoryMiB:{available:stats(samples.map(e=>e.available),1024),pss:stats(samples.map(e=>e.pss),1024),swap:stats(samples.map(e=>e.swap),1024)},
    acousticWindows:select('acoustic').filter(e=>e.cues>0).length,
    acousticLatencyMs:stats(select('acoustic').filter(e=>e.cues>0).map(e=>e.elapsed)),
    frames:frames.length,verified:frames.filter(e=>e.verified).length,offPage:frames.filter(e=>!e.onPage||e.page!==e.expectedPage).length,
    pages:transitions.map(e=>e.page),frameGapMs:stats(gaps),
    attempts:taps.length,dispatchMs:latency('dispatch'),postFrameMs:latency('paint'),ackMs:latency('ack'),
    badAck:acks.filter(e=>e.paused||Math.abs(e.dest-e.ms)>100||e.word!==e.wanted).length,
    verifiedTaps:taps.filter(e=>e.verified).length,
    referenceErrorMs:stats(frames.filter(e=>e.reference!=null).map(e=>Math.abs(e.time-e.reference))),
    verifiedErrorMs:stats(frames.filter(e=>e.reference!=null&&e.verified).map(e=>Math.abs(e.time-e.reference))),
    estimatedErrorMs:stats(frames.filter(e=>e.reference!=null&&!e.verified).map(e=>Math.abs(e.time-e.reference))),
    tapReferenceErrorMs:stats(select('dispatch').filter(e=>e.reference!=null).map(e=>Math.abs(e.dest-e.reference))),
    errors:select('error').length+select('startupError').length}));
}
if (firstVisits.size > 1) {
  const keys = [...reference.keys()].filter(k => [...firstVisits.values()].every(m => m.has(k)));
  if (!keys.length) throw Error('No common reference words.');
  for (const [name, first] of firstVisits) {
    const errors = keys.map(k => first.get(k)).sort((a,b) => a-b);
    const at = p => errors[Math.floor((errors.length - 1) * p)];
    console.log(JSON.stringify({name, afterMs, pairedFirstVisits:errors.length,
      within100ms:errors.filter(e => e <= 100).length,
      medianMs:at(.5), p95Ms:at(.95), worstMs:at(1)}));
  }
}

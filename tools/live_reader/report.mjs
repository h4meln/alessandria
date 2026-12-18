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
  const dispatched=select('dispatch').filter(e=>e.busy);
  const seeded=select('bootstrap')[0]?.seedRows ?? 0;
  const transitions=frames.filter((e,i)=>i===0||frames[i-1].page!==e.page);
  const markers=select('dispatch').concat(select('review')).map(clock);
  const gaps=frames.flatMap((e,i)=>{
    const prev=frames[i-1];
    if(!prev||markers.some(t=>t>=prev.wall&&t<=e.wall))return [];
    return [e.wall-prev.wall];
  });
  const latency=type=>stats(select(type).filter(e=>e.busy).map(e=>e.delay));
  const firstWord=frames.find(e=>e.verified);
  // A correct Android seek callback proves the requested time was reached.
  // Compare that time to independent speech onsets as a separate check.
  const wordChecks = taps.map((tap,i)=>{
    const stop = taps[i+1]?.wall ?? Infinity;
    const steps = events.filter(e=>e.wall >= tap.wall && e.wall < stop);
    const correction = steps.find(e=>e.event==='correction' && e.wanted===tap.wanted);
    const onset = reference.get(tap.wanted);
    const buffered = steps.some(e=>e.event==='dispatch' && e.buffered);
    const resumed = steps.find(e=>e.event==='correctionAck' && e.wanted===tap.wanted && !e.paused);
    const safelyStarted = !!(correction && resumed && resumed.verified && resumed.onPage &&
      resumed.word === tap.wanted && Math.abs(resumed.received - correction.dest) <= 100);
    // A correct seek can still jump back to an old clock at the end of
    // the matched clip. Stop scoring at the next deliberate navigation.
    const until = steps.find(e=>e.event==='scrub' || e.event==='review')?.wall ?? stop;
    const rolling = resumed ? frames.filter(e=>e.wall >= resumed.wall && e.wall < until) : [];
    const moves = rolling.slice(1).map((e,j)=>Math.abs(e.word-rolling[j].word));
    const arrival = steps.find(e=>e.event==='word' && e.word===tap.wanted &&
      e.wall >= (correction ?? tap).wall && e.verified && e.onPage && e.page===e.expectedPage);
    return {ordinal:tap.wanted, initiallyMeasured:tap.verified,
      ...(buffered ? {buffered:true, verifiedPlayback:safelyStarted,
        timeToPlaybackMs:resumed ? resumed.wall-tap.wall : null,
        followingHighlights:rolling.length, largestWordStep:stats(moves)?.max ?? null,
        followingPages:rolling.filter((e,j)=>!j || e.page!==rolling[j-1].page).map(e=>e.page)} : {}),
      firstErrorMs:onset==null?null:tap.dest-onset,
      correctedAfterMs:correction?correction.wall-tap.wall:null,
      finalErrorMs:onset==null?null:(correction??tap).dest-onset,
      measuredOnPage:!!arrival || steps.some(e=>e.event==='correctionAck' && e.wanted===tap.wanted &&
        !e.paused && e.word===tap.wanted && e.verified && e.onPage),
      correctedPlayerMs:steps.find(e=>e.event==='correctionAck' && e.wanted===tap.wanted)?.received};
  });
  // Measure the native stopped clock and its first running acknowledgement.
  // A new gesture superseding the hold is a cancellation, never a recovery.
  const holds = select('transportAck').filter(e=>e.held && e.paused).map(pause=>{
    const command = events.find(e=>e.wall >= pause.wall && e.event==='transport' &&
      (e.action==='play' || e.serial!==pause.serial));
    const resume = command?.action==='play' && command.serial===pause.serial ?
      events.find(e=>e.wall >= command.wall && e.event==='transportAck' &&
        e.serial===pause.serial && !e.paused) : null;
    const pending = frames.filter(e=>e.wall>pause.wall &&
      e.wall < (command?.wall ?? end?.wall ?? Infinity));
    return {serial:pause.serial, positionMs:pause.ms,
      heldMs:resume ? resume.wall-pause.wall : null,
      resumeDriftMs:resume ? resume.ms-pause.ms : null,
      interrupted:!!command && command.serial!==pause.serial,
      highlightsWhileHeld:pending.length};
  });
  // A page can follow the wrong chapter perfectly. Report the wait for
  // a reference in the playing passage, including a failed recovery.
  const scrubChecks = select('scrub').map(scrub => {
    const next = events.find(e => e.wall > scrub.wall &&
      ['tap', 'scrub', 'correction', 'end'].includes(e.event));
    const steps = frames.filter(e => e.wall > scrub.wall && e.wall < (next?.wall ?? Infinity));
    const hits = steps.filter(e => e.reference != null && e.onPage &&
      e.page === e.expectedPage && Math.abs(e.ms - e.reference) <= 2000);
    const delay = e => e ? e.wall - scrub.wall : null;
    return {
      observedMs: (next ?? events.at(-1)).wall - scrub.wall,
      highlights: steps.length, nearbyReferences: hits.length,
      firstNearbyMs: delay(hits[0]),
      firstMeasuredNearbyMs: delay(hits.find(e => e.verified)),
      firstMeasuredMs: delay(steps.find(e => e.verified)),
      pages: steps.filter((e,i) => !i || e.page !== steps[i-1].page).map(e => e.page),
    };
  });
  console.log(JSON.stringify({name,finished:!!end,words:start?.words,
    ...(scrubChecks.length ? {scrubChecks} : {}),
    ...(holds.length ? {holds} : {}),
    observedMillis:(end??events.at(-1))?.wall-start?.wall,
    recognizedSeconds:Math.max(...events.map(e=>e.through)),segments:Math.max(...events.map(e=>e.segments)),
    ...(seeded ? {seededRows:seeded} : {}),
    firstRecognizedAtMs:events.find(e=>seeded ? e.through > 0 : e.segments>0)?.wall,firstVerifiedAtMs:firstWord?.wall,
    memoryMiB:{available:stats(samples.map(e=>e.available),1024),pss:stats(samples.map(e=>e.pss),1024),swap:stats(samples.map(e=>e.swap),1024)},
    acousticWindows:select('acoustic').filter(e=>e.cues>0).length,
    acousticLatencyMs:stats(select('acoustic').filter(e=>e.cues>0).map(e=>e.elapsed)),
    frames:frames.length,verified:frames.filter(e=>e.verified).length,offPage:frames.filter(e=>!e.onPage||e.page!==e.expectedPage).length,
    pages:transitions.map(e=>e.page),frameGapMs:stats(gaps),
    attempts:taps.length,dispatchMs:latency('dispatch'),postFrameMs:latency('paint'),ackMs:latency('ack'),
    badAck:acks.filter((e,i)=>e.paused!==!!dispatched[i]?.buffered ||
      Math.abs(e.dest-e.ms)>100||e.word!==e.wanted).length,
    verifiedTaps:taps.filter(e=>e.verified).length,
    ...(events.some(e=>e.event==='bootstrap'&&e.targets>0)||select('correction').length?{wordChecks}:{}),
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

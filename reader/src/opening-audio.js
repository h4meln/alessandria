export async function openingAudioWindow(url, center, signal, cache) {
  let decoded = cache.buffer;
  let bytes = cache.bytes || 0;
  while ((!decoded || decoded.duration < center + 12) && bytes < 16 * 1024 * 1024 && !cache.complete) {
    bytes = bytes ? bytes * 2 : 2 * 1024 * 1024;
    const response = await fetch(url, { headers: { Range: 'bytes=0-' + (bytes - 1) }, signal });
    if (response.status !== 206) { await response.body?.cancel(); return; }
    const data = await response.arrayBuffer();
    const complete = data.byteLength < bytes;
    decoded = await new OfflineAudioContext(1, 1, 16000).decodeAudioData(data);
    signal.throwIfAborted();
    Object.assign(cache, {buffer: decoded, bytes, complete});
  }
  if (!decoded) return;
  const start = Math.max(0, Math.floor(center - 12));
  if (decoded.duration < center + 5) return;
  const end = Math.min(decoded.duration, start + 24);
  const target = new OfflineAudioContext(1, Math.floor((end - start) * 16000), 16000);
  const source = target.createBufferSource();
  source.buffer = decoded;
  source.connect(target.destination);
  source.start(0, start);
  const samples = (await target.startRendering()).getChannelData(0);
  signal.throwIfAborted();
  return { blob: pcmWave(samples, 16000), start };
}

function pcmWave(samples, rate) {
  const wav = new DataView(new ArrayBuffer(44 + samples.length * 2));
  function tag(offset, value) {
    for (let i = 0; i < value.length; i++) wav.setUint8(offset + i, value.charCodeAt(i));
  }
  tag(0, 'RIFF'); wav.setUint32(4, wav.byteLength - 8, true);
  tag(8, 'WAVE'); tag(12, 'fmt '); wav.setUint32(16, 16, true);
  wav.setUint16(20, 1, true); wav.setUint16(22, 1, true);
  wav.setUint32(24, rate, true); wav.setUint32(28, rate * 2, true);
  wav.setUint16(32, 2, true); wav.setUint16(34, 16, true);
  tag(36, 'data'); wav.setUint32(40, samples.length * 2, true);
  for (let i = 0; i < samples.length; i++) {
    wav.setInt16(44 + i * 2, Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767), true);
  }
  return new Blob([wav.buffer], { type: 'audio/wav' });
}

export async function playbackAudioWindow(audio, signal) {
  signal.throwIfAborted();
  if (audio.playbackRate !== 1) throw new Error('Use 1× speed to check live narration.');
  const context = new AudioContext();
  let start;
  const chunks = [];
  let source;
  let processor;
  try {
    source = context.createMediaStreamSource(audio.captureStream());
    processor = context.createScriptProcessor(4096, 1, 1);
    source.connect(processor);
    processor.connect(context.destination);
    await context.resume();
    processor.onaudioprocess = event => {
      if (audio.seeking || audio.paused) return;
      const frame = event.inputBuffer.getChannelData(0);
      if (start === undefined) {
        if (!frame.some(value => Math.abs(value) > .0001)) return;
        start = audio.currentTime - frame.length / context.sampleRate;
      }
      chunks.push(Float32Array.from(frame));
    };
    await new Promise((resolve, reject) => {
      const interruptions = ['seeking', 'pause', 'ratechange', 'ended'];
      const cleanup = () => {
        clearTimeout(timer);
        signal.removeEventListener('abort', stop);
        for (const event of interruptions) audio.removeEventListener(event, stop);
      };
      const stop = () => {
        cleanup();
        reject(new DOMException('Playback changed during timing capture.', 'AbortError'));
      };
      const timer = setTimeout(() => { cleanup(); resolve(); }, 14500);
      signal.addEventListener('abort', stop, { once: true });
      for (const event of interruptions) audio.addEventListener(event, stop, { once: true });
    });
    const length = chunks.reduce((sum, frame) => sum + frame.length, 0);
    if (length < context.sampleRate * 5) throw new Error('Keep playback running while checking timing.');
    const samples = new Float32Array(length);
    let offset = 0;
    for (const frame of chunks) { samples.set(frame, offset); offset += frame.length; }
    return { blob: pcmWave(samples, context.sampleRate), start };
  } finally {
    processor?.disconnect();
    source?.disconnect();
    await context.close();
  }
}

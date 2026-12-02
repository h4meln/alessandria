const blockSize = 192 * 1024;

function encoded(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(reader.result.split(',', 2)[1]);
    reader.onerror = () => reject(reader.error || new Error('Could not read this audio file.'));
    reader.readAsDataURL(blob);
  });
}

export async function transcribeOnDevice(id, blob, language, backend, progress, signal, sampled = false, windowRequest, fullDocument) {
  signal.throwIfAborted();
  const bridge = window.AndroidWhisper;
  if (!bridge) throw new Error('On-device Whisper is available in the Android app.');
  if (sampled && !bridge.startSampled) throw new Error('Audiobook samples require the updated Android app.');
  const sourceDocument = windowRequest?.document ?? fullDocument;
  const resume = !windowRequest && bridge.hasWork(id);
  let startedSaved = false;
  if (!resume) {
    while (document.hidden || window.AndroidLibraryWork?.isVisible() === false) {
      await new Promise(resolve => setTimeout(resolve, 650));
      signal.throwIfAborted();
    }
    if (windowRequest?.bookId) {
      startedSaved = Boolean(bridge.startSavedWindow?.(id, windowRequest.bookId, language, backend, windowRequest.center, windowRequest.seconds));
    }
    if (!sourceDocument && !startedSaved) {
      const error = bridge.begin(id, language, blob.size, backend);
      if (error) throw new Error(error);
    }
  }
  let finished = false;
  try {
    if (fullDocument && !resume) {
      if (!window.AndroidFolders.transcribeDocument(fullDocument.tree, fullDocument.documentId, id, language, backend))
        throw new Error('Could not start transcription from this folder.');
    } else if (sourceDocument && !resume) {
      const started = window.AndroidFolders?.transcribeWindow?.(
        sourceDocument.tree, sourceDocument.documentId, id, language, backend, windowRequest.center, windowRequest.seconds,
      );
      if (!started) throw new Error('Could not read the requested audiobook segment.');
    } else if (!resume && !startedSaved) {
      for (let offset = 0; offset < blob.size; offset += blockSize) {
        signal.throwIfAborted();
        const data = await encoded(blob.slice(offset, offset + blockSize));
        if (!bridge.append(id, data)) throw new Error('Could not save the temporary audio copy. Check available device storage.');
      }
      signal.throwIfAborted();
      if (windowRequest?.bookId) bridge.retainWindowInput?.(id, windowRequest.bookId);
      const started = windowRequest ? bridge.startWindow(id, windowRequest.center, windowRequest.seconds)
        : sampled ? bridge.startSampled(id) : bridge.start(id);
      if (!started) throw new Error('Could not start background Whisper. Open the app and retry.');
    }
    let cursor = 0;
    let lastProgress = -1;
    let lastBackend;
    let stopping = false;
    for (;;) {
      if (signal.aborted && !stopping) {
        bridge.cancel(id);
        stopping = true;
      }
      const state = JSON.parse(bridge.status(id, cursor));
      if (state.state === 'stopped') throw new DOMException('Transcription stopped', 'AbortError');
      if (state.state === 'done') {
        finished = true;
        return state;
      }
      if (state.state === 'error') throw new Error(state.message);
      cursor = state.cursor;
      if (state.progress !== lastProgress || state.backend !== lastBackend || state.preview.length) {
        lastProgress = state.progress;
        lastBackend = state.backend;
        progress(lastProgress, state.preview, lastBackend);
      }
      await new Promise(resolve => setTimeout(resolve, 650));
    }
  } finally {
    if (!finished) bridge.discard(id);
  }
}

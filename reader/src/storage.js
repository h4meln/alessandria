const database = new Promise((resolve, reject) => {
  const request = indexedDB.open('alessandria', 1);
  request.onupgradeneeded = () => {
    request.result.createObjectStore('books', { keyPath: 'id' });
    request.result.createObjectStore('files', { keyPath: 'id' });
  };
  request.onsuccess = () => resolve(request.result);
  request.onerror = () => reject(request.error);
});

async function transaction(stores, mode, work) {
  const db = await database;
  return new Promise((resolve, reject) => {
    const tx = db.transaction(stores, mode);
    let result;
    try { result = work(tx); }
    catch (error) {
      // A synchronous clone error must roll back earlier writes too.
      tx.abort();
      reject(error);
      return;
    }
    tx.oncomplete = () => resolve(Array.isArray(result) ? result.map(request => request.result) : result?.result);
    tx.onabort = () => reject(tx.error || new Error('Storage transaction aborted.'));
    tx.onerror = () => reject(tx.error);
  });
}

// Audio positions change during playback and after every seek. Array keys
// keep these tiny records separate from file and comic keys (all strings).
const positionKey = id => ['audio-position', id];
const positions = IDBKeyRange.bound(['audio-position'], positionKey([]));
export async function allBooks() {
  const [books, saved] = await transaction(['books', 'files'], 'readonly', tx => [
    tx.objectStore('books').getAll(), tx.objectStore('files').getAll(positions),
  ]);
  const times = new Map(saved.map(row => [row.id[1], row.time]));
  for (const book of books) if (book.kind === 'audio' && times.has(book.id)) book.time = times.get(book.id);
  return books;
}

export const saveAudioPosition = (id, time) => transaction(['files'], 'readwrite', tx =>
  tx.objectStore('files').put({ id: positionKey(id), time }));
const comicKey = (id, index) => `${id}:${index}`;
const comicRange = id => IDBKeyRange.bound(`${id}:`, `${id};`, false, true);
export const openFiles = id => transaction(['files'], 'readonly', tx => tx.objectStore('files').get(id));
export const openComicPage = (id, index) =>
  transaction(['files'], 'readonly', tx => tx.objectStore('files').get(comicKey(id, index)))
    .then(row => row?.blob);
function putBook(tx, book) {
  // A full save includes the current time, including an explicit reset to zero.
  if (book.kind === 'audio') tx.objectStore('files').delete(positionKey(book.id));
  return tx.objectStore('books').put(book);
}
export const saveBooks = books => transaction(['books', 'files'], 'readwrite', tx => {
  for (const book of books) putBook(tx, book);
});
export const saveBook = book => transaction(book.kind === 'audio' ? ['books', 'files'] : ['books'],
  'readwrite', tx => putBook(tx, book));
export const addBook = (book, files) => transaction(['books', 'files'], 'readwrite', tx => {
  tx.objectStore('books').add(book);
  tx.objectStore('files').add({ id: book.id, files });
});
export const addFolderBooks = books => transaction(['books', 'files'], 'readwrite', tx => {
  const booksStore = tx.objectStore('books');
  const filesStore = tx.objectStore('files');
  for (const book of books) {
    booksStore.add(book);
    filesStore.add({ id: book.id, files: [] });
  }
});

export async function copyFolderBook(book, files) {
  const updated = { ...book, folderFile: undefined };
  await transaction(['books', 'files'], 'readwrite', tx => {
    putBook(tx, updated);
    tx.objectStore('files').put({ id: book.id, files });
  });
  delete book.folderFile;
}

export async function addComic(book, images, signal, replace = false) {
  const paths = [];
  const natural = new Intl.Collator(undefined, { numeric: true });
  try {
    for await (const { name, blob } of images) {
      signal.throwIfAborted();
      const index = paths.length;
      await transaction(['files'], 'readwrite', tx =>
        tx.objectStore('files').add({ id: comicKey(book.id, index), blob }));
      paths.push({ name, index });
    }
    if (!paths.length) throw new Error('Comic archive contains no supported images.');
    signal.throwIfAborted();
    paths.sort((a, b) => natural.compare(a.name, b.name));
    const pageOrder = paths.map(({ index }) => index);
    const cover = await transaction(['files'], 'readonly', tx => tx.objectStore('files').get(comicKey(book.id, pageOrder[0])));
    const updated = { ...book, pageCount: paths.length };
    if (cover.blob.size < 24 * 1024 * 1024) updated.cover = cover.blob;
    if (replace) delete updated.folderFile;
    await transaction(['books', 'files'], 'readwrite', tx => {
      const method = replace ? 'put' : 'add';
      tx.objectStore('books')[method](updated);
      tx.objectStore('files')[method]({ id: book.id, pageOrder });
    });
    Object.assign(book, updated);
    if (replace) delete book.folderFile;
  } catch (error) {
    await transaction(['files'], 'readwrite', tx => tx.objectStore('files').delete(comicRange(book.id)));
    throw error;
  }
}

export const removeBook = id => transaction(['books', 'files'], 'readwrite', tx => {
  tx.objectStore('books').delete(id);
  tx.objectStore('files').delete(id);
  tx.objectStore('files').delete(positionKey(id));
  tx.objectStore('files').delete(comicRange(id));
});

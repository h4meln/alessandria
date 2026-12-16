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
    const result = work(tx);
    tx.oncomplete = () => resolve(result?.result);
    tx.onabort = () => reject(tx.error || new Error('Storage transaction aborted.'));
    tx.onerror = () => reject(tx.error);
  });
}

export const allBooks = () => transaction(['books'], 'readonly', tx => tx.objectStore('books').getAll());
const comicKey = (id, index) => `${id}:${index}`;
const comicRange = id => IDBKeyRange.bound(`${id}:`, `${id};`, false, true);
export const openFiles = id => transaction(['files'], 'readonly', tx => tx.objectStore('files').get(id));
export const openComicPage = (id, index) =>
  transaction(['files'], 'readonly', tx => tx.objectStore('files').get(comicKey(id, index)))
    .then(row => row?.blob);
export const saveBooks = books => transaction(['books'], 'readwrite', tx => {
  const store = tx.objectStore('books');
  for (const book of books) store.put(book);
});
export const saveBook = book => transaction(['books'], 'readwrite', tx => tx.objectStore('books').put(book));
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
    tx.objectStore('books').put(updated);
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
  tx.objectStore('files').delete(comicRange(id));
});

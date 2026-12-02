const separateFiles = { id: '', path: 'Imported files', name: 'Imported files', parentId: null };

export function groupLibrary(books, sources) {
  const groups = new Map(sources.map(({ id, path }) => [id, { id, sourceId: id, path, name: path, parentId: null, books: [] }]));
  for (const book of books) {
    let parts = [];
    if (book.sourceKey) {
      try { parts = JSON.parse(book.sourceKey); } catch { /* Imported separately. */ }
    }
    if (!Array.isArray(parts)) parts = [];
    const source = book.sourceId ?? parts[0];
    let folder = groups.get(source);
    if (!folder) {
      if (!groups.has('')) groups.set('', { ...separateFiles, books: [] });
      folder = groups.get('');
    } else {
      const directories = String(parts[1] ?? '').split('/');
      if (parts[2] !== 'images') directories.pop();
      const path = [];
      for (const name of directories.filter(Boolean)) {
        path.push(name);
        const id = JSON.stringify([source, path.join('/')]);
        if (!groups.has(id)) groups.set(id, {
          id, sourceId: source, name, path: folder.path + '/' + name, parentId: folder.id, books: [],
        });
        folder = groups.get(id);
      }
    }
    folder.books.push(book);
  }
  return groups.size ? [...groups.values()] : [{ ...separateFiles, books: [] }];
}

export function attachFolderPaging(viewport, move, isTagActive) {
  let touch;
  let suppressClickUntil = 0;
  let wheelDistance = 0;
  let lastWheel = 0;
  let lastMove = 0;

  viewport.addEventListener('pointerdown', event => {
    suppressClickUntil = 0;
    if (event.pointerType !== 'touch' || !event.isPrimary || isTagActive()
      || event.target.closest('button:not(.book),input,select,a')) return;
    touch = { id: event.pointerId, x: event.clientX, y: event.clientY };
  });
  viewport.addEventListener('pointermove', event => {
    if (touch?.id !== event.pointerId) return;
    const x = Math.abs(event.clientX - touch.x);
    const y = Math.abs(event.clientY - touch.y);
    if (y > 12 && y > x) touch = undefined;
  });
  viewport.addEventListener('pointerup', event => {
    if (touch?.id !== event.pointerId) return;
    const x = event.clientX - touch.x;
    const y = event.clientY - touch.y;
    touch = undefined;
    if (Math.abs(x) >= 52 && Math.abs(x) > 1.35 * Math.abs(y) && move(x < 0 ? 1 : -1)) {
      suppressClickUntil = performance.now() + 300;
    }
  });
  viewport.addEventListener('pointercancel', event => {
    if (touch?.id === event.pointerId) touch = undefined;
  });
  viewport.addEventListener('click', event => {
    if (event.detail && event.target.closest('.book') && performance.now() < suppressClickUntil) {
      event.preventDefault();
      event.stopImmediatePropagation();
    }
  }, true);
  viewport.addEventListener('wheel', event => {
    if (isTagActive() || Math.abs(event.deltaX) <= Math.abs(event.deltaY)) return;
    const now = performance.now();
    if (now - lastWheel > 120 || Math.sign(wheelDistance) !== Math.sign(event.deltaX)) wheelDistance = 0;
    lastWheel = now;
    wheelDistance += event.deltaX * (event.deltaMode === 1 ? 16 : 1);
    if (now - lastMove < 380 || Math.abs(wheelDistance) < 36) return;
    if (move(wheelDistance > 0 ? 1 : -1)) {
      event.preventDefault();
      lastMove = now;
      wheelDistance = 0;
    }
  }, { passive: false });

  return pointerId => {
    if (touch?.id === pointerId) touch = undefined;
  };
}

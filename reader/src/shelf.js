export function dimensions(book, scaling, baseWidth = 1.65) {
  const count = book.spinePages || book.pageCount;
  const scale = scaling && Number.isFinite(count) && count > 0
    ? Math.min(1, Math.sqrt(count / 1250)) : .32;
  const height = { pdf: 11.55, manga: 11.4, audio: 10.75 }[book.kind] || 11.15;
  const cover = height * 0.67;
  return { height, cover, width: baseWidth + 3.6 * scale };
}

export function packShelves(items, width, scaling, rem, baseWidth) {
  const shelves = [];
  const gap = 0.36 * rem;
  const books = items.map(book => ({ book, ...dimensions(book, scaling, baseWidth) }));
  for (let first = 0; first < books.length;) {
    let filled = 0;
    let uprightEnd = first;
    let best;
    for (let i = first; i < books.length; i++) {
      const space = filled + (i === first ? 0 : gap);
      const footprint = space + books[i].height * rem;
      if (footprint <= width) {
        const top = books[i + 1];
        const stackedWidth = top ? space + Math.max(books[i].height, top.height) * rem : Infinity;
        const candidate = stackedWidth <= width ? { end: i + 1, footprint: stackedWidth, stack: 2 }
          : { end: i, footprint, stack: 1 };
        if (!best || candidate.end > best.end || (candidate.end === best.end && candidate.stack > best.stack)) best = candidate;
      }
      if (i > first && space + books[i].width * rem > width) break;
      filled = space + books[i].width * rem;
      uprightEnd = i;
    }
    const end = best?.end ?? uprightEnd;
    const row = books.slice(first, end + 1);
    const stack = best?.stack ?? 0;
    if (stack) for (const book of row.slice(-stack)) book.horizontal = true;
    const upright = row.length - stack;
    if (upright >= 3 && width - (best?.footprint ?? filled) >= .9 * rem) {
      row[Math.floor(upright / 2)].lean = true;
    }
    shelves.push(row);
    first = end + 1;
  }
  return shelves;
}

export function shelfGestures(shelves, cancelFolderSwipe) {
  let selected;
  let candidate;
  let timer;
  let pointer;
  let quietUntil = 0;
  let frame;

  function preview(book) {
    if (selected === book) return;
    selected?.classList.remove('peek');
    selected = book;
    selected?.classList.add('peek');
  }

  function delayPreview(book) {
    if (candidate === book) return;
    clearTimeout(timer);
    candidate = book;
    timer = setTimeout(() => {
      preview(book?.isConnected ? book : undefined);
    }, book ? 210 : 160);
  }

  function clear() {
    clearTimeout(timer);
    candidate = undefined;
    preview();
    const extracted = shelves.querySelector('.book-extracted');
    extracted?.classList.remove('book-extracted');
    for (const property of ['--grab-turn', '--grab-tilt']) extracted?.style.removeProperty(property);
  }

  function update() {
    frame = undefined;
    if (!pointer || performance.now() < quietUntil) return;
    const { x, y } = pointer;
    const extracted = shelves.querySelector('.book-extracted');
    if (extracted) {
      const bounds = extracted.getBoundingClientRect();
      const model = extracted.querySelector('.inspection-model');
      const width = model.offsetWidth;
      const height = model.offsetHeight;
      const center = bounds.left + bounds.width / 2 + parseFloat(extracted.style.getPropertyValue('--peek-shift') || 0);
      const vertical = bounds.bottom - height / 2;
      if (Math.abs(x - center) > width * .9 + 12 || Math.abs(y - vertical) > height * .78 + 15) {
        clear();
        delayPreview(document.elementFromPoint(x, y)?.closest('.book'));
        return;
      }
      const horizontal = Math.max(-1, Math.min(1, (x - center) / (width * .53)));
      const tilt = Math.max(-12, Math.min(12, (vertical - y) / 5));
      extracted.style.setProperty('--grab-turn', 178 * horizontal ** 3 + 'deg');
      extracted.style.setProperty('--grab-tilt', tilt + 'deg');
      return;
    }
    const next = document.elementFromPoint(x, y)?.closest('.book');
    delayPreview(shelves.contains(next) ? next : undefined);
  }

  let contact;
  let hold;
  let suppressClick = false;
  function release() {
    clearTimeout(hold);
    if (contact?.previewing) preview();
    contact = undefined;
  }
  shelves.addEventListener('pointerdown', event => {
    release();
    suppressClick = false;
    const book = event.target.closest('.book');
    if (!event.isPrimary || event.pointerType !== 'touch' || !book) return;
    contact = { id: event.pointerId, x: event.clientX, y: event.clientY, book };
    if (book.classList.contains('book-extracted')) return;
    hold = setTimeout(() => {
      if (!book.isConnected) return;
      contact.previewing = true;
      suppressClick = true;
      cancelFolderSwipe(contact.id);
      preview(book);
    }, 320);
  });
  shelves.addEventListener('pointermove', event => {
    if (contact?.id !== event.pointerId) return;
    const dx = event.clientX - contact.x;
    const dy = event.clientY - contact.y;
    if (Math.hypot(dx, dy) < 7) return;
    clearTimeout(hold);
    if (!contact.book.classList.contains('book-extracted')) return;
    if (!contact.rotating && Math.abs(dx) <= Math.abs(dy)) return;
    contact.rotating = suppressClick = true;
    cancelFolderSwipe(contact.id);
    const model = contact.book.querySelector('.inspection-model');
    const turn = Math.max(-1, Math.min(1, dx / Math.max(32, model.offsetWidth / 2)));
    contact.book.style.setProperty('--grab-turn', turn * 178 + 'deg');
    contact.book.style.setProperty('--grab-tilt', Math.max(-12, Math.min(12, -dy / 5)) + 'deg');
  });
  for (const type of ['pointerup', 'pointercancel']) {
    shelves.addEventListener(type, event => { if (contact?.id === event.pointerId) release(); });
  }
  shelves.addEventListener('click', event => {
    if (!suppressClick || !event.detail) return;
    suppressClick = false;
    event.preventDefault();
    event.stopImmediatePropagation();
  }, true);

  document.addEventListener('pointermove', event => {
    if (event.pointerType === 'touch' || event.buttons) return;
    if (pointer && Math.hypot(event.clientX - pointer.x, event.clientY - pointer.y) < 3) return;
    pointer = { x: event.clientX, y: event.clientY };
    if (frame === undefined) frame = requestAnimationFrame(update);
  }, { passive: true });

  document.addEventListener('scroll', () => {
    quietUntil = performance.now() + 220;
    clear();
  }, { capture: true, passive: true });
  document.documentElement.addEventListener('pointerleave', clear);
  return clear;
}

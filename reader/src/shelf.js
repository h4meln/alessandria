export function dimensions(book, baseWidth = 1.65) {
  const count = book.spinePages || book.pageCount;
  const width = Number.isFinite(count) && count > 0
    ? Math.min(5.1, Math.max(1.05, .48 + count * .0042)) : baseWidth + .9;
  const height = { pdf: 11.55, manga: 11.4, audio: 10.75 }[book.kind] || 11.15;
  const cover = height * 0.67;
  return { height, cover, width };
}

export function packShelves(items, width, rem, baseWidth) {
  const shelves = [];
  const gap = .06 * rem;
  const books = items.map(book => ({ book, ...dimensions(book, baseWidth) }));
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
    extracted?.classList.remove('book-extracted', 'book-pulling');
    extracted?.style.removeProperty('--extension');
  }

  function update() {
    frame = undefined;
    if (!pointer || performance.now() < quietUntil || contact) return;
    const { x, y } = pointer;
    const next = document.elementFromPoint(x, y)?.closest('.book');
    delayPreview(shelves.contains(next) ? next : undefined);
  }

  let contact;
  let hold;
  let suppressClick = false;
  let openTimer;
  function startPull(dragging = false) {
    if (!contact?.book.isConnected || contact.pulling) return;
    contact.pulling = suppressClick = true;
    cancelFolderSwipe(contact.id);
    preview();
    if (dragging) contact.book.classList.add('book-pulling');
    contact.book.dispatchEvent(new Event('shelfextract'));
    contact.book.setPointerCapture?.(contact.id);
  }

  function release(open = false) {
    clearTimeout(hold);
    const gesture = contact;
    contact = undefined;
    if (!gesture) return;
    if (!gesture.pulling) {
      if (open && gesture.retargeted) {
        suppressClick = true;
        gesture.book.dispatchEvent(new Event('shelfopen'));
      }
      return;
    }
    const { book } = gesture;
    book.classList.remove('book-pulling');
    book.style.removeProperty('--extension');
    if (!open) {
      book.classList.remove('book-extracted');
      return;
    }
    openTimer = setTimeout(() => {
      if (book.isConnected && !document.querySelector('dialog[open]')) book.dispatchEvent(new Event('shelfopen'));
    }, 0);
  }

  document.addEventListener('pointerdown', event => {
    if (!event.isPrimary) return;
    clearTimeout(openTimer);
    release();
    suppressClick = false;
    if (!event.isPrimary || event.pointerType !== 'touch' || !shelves.contains(event.target)) return;
    // Android expands nearby tap targets. Resolve narrow spines at the actual finger coordinate.
    const book = document.elementFromPoint(event.clientX, event.clientY)?.closest('.book');
    if (!book || !shelves.contains(book)) return;
    contact = { id: event.pointerId, x: event.clientX, y: event.clientY, book, pulling: false,
      retargeted: book !== event.target.closest('.book') };
    hold = setTimeout(startPull, 160);
  }, true);
  document.addEventListener('pointermove', event => {
    if (contact?.id !== event.pointerId) return;
    const dx = event.clientX - contact.x;
    const dy = event.clientY - contact.y;
    if (!contact.pulling) {
      if (Math.hypot(dx, dy) < 6) return;
      clearTimeout(hold);
      if (Math.abs(dx) <= Math.abs(dy) * 1.25) { release(); return; }
      startPull(true);
    }
    if (contact.book.classList.contains('book-pulling')) {
      contact.book.style.setProperty('--extension', String(Math.min(1, Math.abs(dx) / 44)));
    }
  });
  document.addEventListener('touchmove', event => {
    if (contact?.pulling && event.cancelable) event.preventDefault();
  }, { passive: false });
  shelves.addEventListener('contextmenu', event => {
    if (contact?.pulling) event.preventDefault();
  });
  for (const type of ['pointerup', 'pointercancel']) {
    document.addEventListener(type, event => {
      if (contact?.id === event.pointerId) release(type === 'pointerup');
    });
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
    if (!contact?.pulling) { release(); clear(); }
  }, { capture: true, passive: true });
  document.documentElement.addEventListener('pointerleave', event => {
    if (event.pointerType !== 'touch') clear();
  });
  return clear;
}

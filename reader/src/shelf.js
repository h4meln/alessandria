export function dimensions(book) {
  const count = Number(book.spinePages) || Number(book.pageCount);
  const width = Number.isFinite(count) && count > 0
    ? Math.min(5.1, Math.max(1.05, .48 + count * .0042)) : 2.55;
  const height = 11.15;
  const cover = height * 0.67;
  return { height, cover, width };
}

export function packShelves(items, width, rem) {
  const shelves = [];
  const gap = .06 * rem;
  const books = items.map(book => ({ book, ...dimensions(book) }));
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

export function shelfGestures(shelves, cancelFolderSwipe, placements = new WeakMap()) {
  const viewport = shelves.closest('.shelf-viewport') ?? shelves;
  let hover;
  let pointer;
  let quietUntil = 0;

  function clear() {
    hover = undefined;
    pointer = undefined;
    resetSweep();
    const extracted = shelves.querySelector('.book-extracted');
    extracted?.classList.remove('book-extracted', 'book-pulling');
    extracted?.style.removeProperty('--extension');
  }

  function update() {
    if (!pointer || performance.now() < quietUntil || contact) return;
    const {x, y} = pointer;
    const row = document.elementFromPoint(x,y)?.closest('.shelf');
    if (!row || !shelves.contains(row)) {
      hover = undefined;
      setSweepBook(undefined);
      return;
    }
    if (hover?.row !== row) {
      hover = {row, slots:restingSlots(row), lastX:x, lastY:y};
    }
    sweep(hover, x, y);
  }

  let contact;
  let deferredOpen;
  let suppressClick = false;
  let currentBook;
  const returningBooks = new Map();
  const returnDuration = 330;
  const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
  function stopPlacement(book) {
    placements.get(book)?.cancel();
    placements.delete(book);
  }

  function finishReturn(book) {
    const motion = returningBooks.get(book);
    if (!motion) return;
    returningBooks.delete(book);
    motion.cancel();
    book.classList.remove('sweep-book');
  }

  function returnBook(book) {
    const carriage = book.querySelector('.book-carriage');
    const from = getComputedStyle(carriage).transform;
    book.classList.remove('sweep-current', 'book-extracted');
    book.style.removeProperty('--extension');
    if (reducedMotion.matches) {
      book.classList.remove('sweep-book');
      return;
    }
    // Keep a short trailing wave even when one input sample crosses many spines.
    for (const [older, motion] of returningBooks) {
      if (returningBooks.size > 1) finishReturn(older);
      else motion.currentTime = Math.max(motion.currentTime ?? 0, returnDuration * .45);
    }
    const motion = carriage.animate([
      {transform:from},
      {transform:'translateZ(0px)'},
    ], {duration:returnDuration, easing:'cubic-bezier(.3,.2,.3,1)'});
    returningBooks.set(book, motion);
    motion.onfinish = () => {
      if (returningBooks.get(book) === motion) finishReturn(book);
    };
  }

  function setSweepBook(book) {
    if (book === currentBook) return;
    if (currentBook) returnBook(currentBook);
    currentBook = book;
    if (!book) return;
    finishReturn(book);
    stopPlacement(book);
    book.classList.add('sweep-book', 'sweep-current');
    book.style.setProperty('--extension', '1');
    book.dispatchEvent(new CustomEvent('shelfextract', {detail:'sweep'}));
  }

  function resetSweep() {
    setSweepBook(undefined);
    for (const book of returningBooks.keys()) finishReturn(book);
  }

  function restingSlots(row) {
    // Read the resting spine positions together without disturbing the placement
    // animations. A vertical scroll must leave unvisited books in their queue.
    row.classList.add('measure-spines');
    const slots = [...row.querySelectorAll('.book')].map(book => {
      const corners = Array.from(book.querySelectorAll('.spine-corner'), point => point.getBoundingClientRect());
      return {book, corners, left:Math.min(...corners.map(p=>p.x)), right:Math.max(...corners.map(p=>p.x)),
        top:Math.min(...corners.map(p=>p.y)), bottom:Math.max(...corners.map(p=>p.y))};
    });
    row.classList.remove('measure-spines');
    return slots;
  }

  function bookAt(slots, px, py) {
    const hit = slots.find(s => px >= s.left && px <= s.right && py >= s.top && py <= s.bottom &&
      [1,-1].some(sign => s.corners.every((a,j) => {
        const b = s.corners[(j+1)%4];
        return sign * ((b.x-a.x)*(py-a.y) - (b.y-a.y)*(px-a.x)) >= -.1;
      })));
    if (hit) return hit.book;
    // Bridge narrow gaps between projected spines without stealing an exact hit.
    let nearest, best = 5;
    for (const slot of slots) {
      for (let i=0; i<slot.corners.length; i++) {
        const a=slot.corners[i], b=slot.corners[(i+1)%slot.corners.length];
        const dx=b.x-a.x, dy=b.y-a.y;
        const t=Math.min(1,Math.max(0,((px-a.x)*dx+(py-a.y)*dy)/(dx*dx+dy*dy || 1)));
        const distance=Math.hypot(px-a.x-t*dx,py-a.y-t*dy);
        if(distance<best) { best=distance; nearest=slot.book; }
      }
    }
    return nearest;
  }

  function sweep(tracker, x, y) {
    const dx = x - tracker.lastX, dy = y - tracker.lastY;
    const distance = Math.hypot(dx,dy);
    // Only the trailing edge can still be visible when this event is painted.
    const steps = Math.max(1, Math.min(12, Math.ceil(distance / 5)));
    const span = Math.min(1, 60 / (distance || 1));
    for (let i=1; i<=steps; i++) {
      const fraction = span * (1 - i/steps);
      const px = x - dx*fraction, py = y - dy*fraction;
      setSweepBook(bookAt(tracker.slots, px, py));
    }
    tracker.lastX = x;
    tracker.lastY = y;
  }
  function release(open) {
    if (!contact) return;
    const selected = contact.pulling ? currentBook : contact.pressed;
    const book = selected?.isConnected ? selected : selected?.dataset.bookId
      ? shelves.querySelector('.book[data-book-id="' + CSS.escape(selected.dataset.bookId) + '"]') : undefined;
    const dragged = Boolean(contact.pulling);
    contact = undefined;
    setSweepBook(undefined);
    if (open && book?.isConnected) {
      // Opening a light-dismissible dialog inside pointerup makes Android
      // dismiss it on the trailing tap. Consume that click before opening.
      const show = () => {
        if (deferredOpen?.show !== show) return;
        clearTimeout(deferredOpen.timer);
        deferredOpen = undefined;
        if (book.isConnected) book.dispatchEvent(new CustomEvent('shelfopen',{detail:dragged}));
      };
      deferredOpen = {show, timer:setTimeout(show,220)};
    }
  }

  document.addEventListener('pointerdown', event => {
    if (!event.isPrimary || event.button !== 0) return;
    if (deferredOpen) { clearTimeout(deferredOpen.timer); deferredOpen = undefined; }
    suppressClick = false;
    const row = event.target.closest('.shelf');
    if (!row || !shelves.contains(row)) { clear(); return; }
    const slots = hover?.row === row ? hover.slots : restingSlots(row);
    const book = bookAt(slots, event.clientX, event.clientY) ?? event.target.closest('.book');
    if (!book) return;
    contact = {id:event.pointerId,pressed:book,slots,x:event.clientX,y:event.clientY,lastX:event.clientX,lastY:event.clientY};
    suppressClick = true;
    hover = pointer = undefined;
    setSweepBook(book);
  }, true);
  document.addEventListener('pointermove', event => {
    if (contact?.id !== event.pointerId) return;
    const dx = event.clientX - contact.x, dy = event.clientY - contact.y;
    if (!contact.pulling) {
      if (Math.abs(dy) >= 9 && Math.abs(dy) > Math.abs(dx)) { release(false); return; }
      if (Math.abs(dx) < 7) return;
      contact.pulling = true;
      cancelFolderSwipe(contact.id);
      viewport.setPointerCapture(event.pointerId);
    }
    sweep(contact,event.clientX,event.clientY);
  });
  shelves.addEventListener('contextmenu', event => { if (contact) event.preventDefault(); });
  document.addEventListener('pointerup', event => {
    if (contact?.id !== event.pointerId) return;
    if (contact.pulling) sweep(contact,event.clientX,event.clientY);
    release(true);
  });
  document.addEventListener('pointercancel', event => { if (contact?.id === event.pointerId) release(false); });
  document.addEventListener('click', event => {
    if (!suppressClick || !event.detail) return;
    suppressClick = false;
    event.preventDefault();
    event.stopImmediatePropagation();
    deferredOpen?.show();
  }, true);

  document.addEventListener('pointermove', event => {
    if (event.pointerType === 'touch' || event.buttons) return;
    if (pointer && pointer.x === event.clientX && pointer.y === event.clientY) return;
    pointer = { x: event.clientX, y: event.clientY };
    update();
  }, { passive: true });

  document.addEventListener('scroll', () => {
    quietUntil = performance.now() + 220;
    if (contact && !contact.pulling) release();
    if (!contact && (hover || pointer || currentBook || returningBooks.size)) clear();
  }, { capture: true, passive: true });
  document.documentElement.addEventListener('pointerleave', event => {
    if (event.pointerType !== 'touch') clear();
  });
  return clear;
}

export function dimensions(book) {
  const count = Number(book.spinePages) || Number(book.pageCount);
  const width = Number.isFinite(count) && count > 0
    ? Math.min(5.1, Math.max(1.05, .48 + count * .0042)) : 2.55;
  const height = { pdf: 11.55, manga: 11.4, audio: 10.75 }[book.kind] || 11.15;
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

export function shelfGestures(shelves, cancelFolderSwipe) {
  const viewport = shelves.closest('.shelf-viewport') ?? shelves;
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
  let settling;
  const returns = new Map();

  function leaveSweep(book) {
    if (!book) return;
    book.classList.remove('sweep-current');
    clearTimeout(returns.get(book));
    returns.set(book, setTimeout(() => {
      book.classList.remove('sweep-book', 'book-extracted');
      returns.delete(book);
    }, 150));
  }

  function enterSweep(book) {
    if (contact.current === book) return;
    leaveSweep(contact.current);
    contact.current = book;
    if (!book) return;
    clearTimeout(returns.get(book));
    returns.delete(book);
    book.classList.add('sweep-current', 'sweep-book');
    if (!book.classList.contains('book-extracted')) book.dispatchEvent(new CustomEvent('shelfextract',{detail:'sweep'}));
  }

  function bookAt(slots, px, py) {
    const hit = slots.find(({corners}) => corners.every(([ax,ay],j) => {
      const [bx,by] = corners[(j+1)%4];
      return (bx-ax)*(py-ay) - (by-ay)*(px-ax) >= -.1;
    }));
    return (hit ?? slots.find(({rect}) => px >= rect.left && px < rect.right && py >= rect.top && py < rect.bottom))?.book;
  }

  function sweep(x, y) {
    const dx = x - contact.lastX, dy = y - contact.lastY;
    const steps = Math.max(1, Math.ceil(Math.hypot(dx,dy) / 5));
    for (let i=1; i<=steps; i++) {
      const px = contact.lastX + dx*i/steps, py = contact.lastY + dy*i/steps;
      enterSweep(bookAt(contact.slots, px, py));
    }
    contact.lastX = x;
    contact.lastY = y;
  }
  function startPull() {
    if (!contact?.book.isConnected || contact.pulling) return;
    contact.pulling = suppressClick = true;
    contact.extension = 1;
    cancelFolderSwipe(contact.id);
    preview();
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
    if (gesture.sweeping) {
      leaveSweep(gesture.current);
      if (open && gesture.current?.isConnected) gesture.current.dispatchEvent(new Event('shelfopen'));
      return;
    }
    book.classList.remove('book-pulling');
    const opening = open && gesture.extension >= .8;
    const model = book.querySelector('.inspection-model');
    const from = getComputedStyle(model).transform;
    book.style.removeProperty('--extension');
    book.classList.toggle('book-extracted', opening);
    const finish = () => {
      if (opening && book.isConnected && !document.querySelector('dialog[open]')) book.dispatchEvent(new Event('shelfopen'));
    };
    if (!open || matchMedia('(prefers-reduced-motion: reduce)').matches) { finish(); return; }
    // Set the destination pose without a competing CSS transition; add a small
    // downward acceleration and a damped rebound in the model's parent space.
    model.style.transition = 'none';
    const to = getComputedStyle(model).transform;
    settling = model.animate([
      { transform: from, easing: 'cubic-bezier(.25,.02,.75,.52)' },
      { transform: 'translateY(3px) ' + to, offset: .68, easing: 'ease-out' },
      { transform: 'translateY(-1px) ' + to, offset: .84, easing: 'ease-in' },
      { transform: to },
    ], { duration: opening ? 180 : 220 });
    model.style.removeProperty('transition');
    settling.onfinish = finish;
  }

  document.addEventListener('pointerdown', event => {
    if (!event.isPrimary) return;
    settling?.cancel();
    release();
    suppressClick = false;
    if (event.pointerType !== 'touch' || !viewport.contains(event.target) ||
        event.target.closest('button:not(.book), input, a')) return;
    // Android expands nearby tap targets. Resolve narrow spines at the actual finger coordinate.
    const row = document.elementFromPoint(event.clientX, event.clientY)?.closest('.shelf')
      ?? [...shelves.querySelectorAll('.shelf')].find(el => {
        const rect = el.getBoundingClientRect();
        return event.clientY >= rect.top - 12 && event.clientY <= rect.bottom + 12;
      });
    if (!row || !shelves.contains(row)) return;
    const slots = [...row.querySelectorAll('.book')].map(book => ({
      book, rect:book.getBoundingClientRect(), coverWidth:book.querySelector('.inspection-model').offsetWidth,
      corners:[...book.querySelectorAll('.spine-corner')].map(point => {
        const {x,y} = point.getBoundingClientRect(); return [x,y];
      })
    }));
    const book = bookAt(slots, event.clientX, event.clientY);
    if (!book) return;
    contact = { id: event.pointerId, x: event.clientX, y: event.clientY, lastX: event.clientX, lastY: event.clientY, slots, book, pulling: false,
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
      contact.sweeping = contact.pulling = suppressClick = true;
      cancelFolderSwipe(contact.id);
      preview();
      // Keep hit targets on the shelf as the visible solids move toward the finger.
      const edges = contact.slots.filter(({rect,coverWidth}) =>
        rect.left < 2*coverWidth || innerWidth-rect.right < 2*coverWidth);
      for (const {book} of edges) {
        book.style.removeProperty('--peek-shift');
        book.classList.add('book-measuring','book-extracted');
      }
      const shifts = edges.map(({book,coverWidth}) => {
        const front = book.querySelector('.inspection-front').getBoundingClientRect();
        return front.width ? Math.max(10-front.left, Math.min(0,innerWidth-10-front.right))*coverWidth/front.width : 0;
      });
      edges.forEach(({book},i) => {
        book.classList.remove('book-extracted');
        book.style.setProperty('--peek-shift', shifts[i]+'px');
      });
      if (edges.length) edges[0].book.getBoundingClientRect();
      for (const {book} of edges) book.classList.remove('book-measuring');
      contact.book.setPointerCapture?.(contact.id);
      enterSweep(contact.book);
    }
    if (contact.sweeping) { sweep(event.clientX,event.clientY); return; }
    const delta = event.clientX - contact.lastX;
    if (!delta) return;
    // After a stationary hold the book is already out, so either first motion pushes it back.
    contact.direction ??= -Math.sign(delta);
    contact.extension = Math.max(0, Math.min(1, contact.extension + delta * contact.direction / 44));
    contact.lastX = event.clientX;
    contact.book.classList.add('book-pulling');
    contact.book.style.setProperty('--extension', String(contact.extension));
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

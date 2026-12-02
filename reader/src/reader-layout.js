import { attachTextPinch } from './text-pinch.js';

export function createBookModel(book, front) {
  const model = document.createElement('span');
  model.className = 'inspection-model';
  model.dataset.binding = String((parseInt(book.id.slice(-2), 16) || 0) % 4);
  model.style.setProperty('--binding', book.color);
  const depth = Math.max(12, Math.min(42, 11 + (book.spinePages || book.pageCount || 140) / 22));
  model.style.setProperty('--depth', depth + 'px');
  for (const face of ['back', 'spine', 'fore', 'top', 'bottom', 'front']) {
    const side = document.createElement('span');
    side.className = 'inspection-face inspection-' + face;
    if (face === 'front') side.append(front);
    if (face === 'back') side.append(front.cloneNode(true));
    if (face === 'spine') {
      side.classList.add('spine');
      const title = document.createElement('span');
      title.className = 'spine-title';
      title.textContent = book.title;
      const stamp = document.createElement('span');
      stamp.className = 'spine-stamp';
      const mark = (model.querySelector('.inspection-back .cover') || front).querySelector('.cover-imprint svg');
      if (mark) stamp.append(mark.cloneNode(true));
      side.append(title, stamp);
    }
    model.append(side);
  }
  return model;
}

export function showBookModel(container, book, front) {
  const stage = document.createElement('div');
  stage.className = 'book-inspection';
  stage.setAttribute('aria-hidden', 'true');
  const model = createBookModel(book, front);
  stage.append(model);
  const rotate = document.createElement('button');
  rotate.className = 'inspection-rotate';
  rotate.type = 'button';
  rotate.textContent = 'Rotate';
  container.replaceChildren(stage, rotate);
  let x = -8;
  let y = -20;
  let pointer;
  function paint() {
    model.style.transform = `rotateX(${x}deg) rotateY(${y}deg)`;
  }
  rotate.onclick = () => { y += 90; paint(); };
  stage.onpointerdown = event => {
    if (!event.isPrimary) return;
    pointer = [event.pointerId, event.clientX, event.clientY];
    stage.setPointerCapture(event.pointerId);
  };
  stage.onpointermove = event => {
    if (pointer?.[0] !== event.pointerId) return;
    y += (event.clientX - pointer[1]) * .8;
    x = Math.max(-65, Math.min(65, x - (event.clientY - pointer[2]) * .6));
    pointer = [event.pointerId, event.clientX, event.clientY];
    paint();
  };
  stage.onlostpointercapture = () => { pointer = undefined; };
  paint();
}

export function installLayout(body, toolbar, state, refresh) {
  const layout = document.createElement('select');
  layout.setAttribute('aria-label', 'Page layout');
  for (const [value, label] of [['page', 'Fit page'], ['width', 'Fit width'], ['spread', 'Two pages']]) {
    layout.add(new Option(label, value));
  }
  layout.value = state.book.readerLayout || 'page';
  body.dataset.layout = layout.value;
  body.dir = state.rtl ? 'rtl' : 'ltr';
  toolbar.querySelector('.reader-toolbar').append(layout);
  const setZoom = value => {
    const zoom = Math.max(1, Math.min(4, value));
    body.style.setProperty('--page-zoom', zoom);
    body.toggleAttribute('data-zoomed', zoom > 1.01);
    return zoom;
  };
  layout.onchange = () => {
    body.dataset.layout = state.book.readerLayout = layout.value;
    state.imageZoom = setZoom(1);
    refresh();
  };
  let pinchAnchor;
  const unpinch = attachTextPinch(body, {
    canPinch: () => state.tool === 'read' && ['pdf', 'manga', 'epub'].includes(state.book.kind)
      && Boolean(body.querySelector('.facsimile')),
    start(point) {
      state.pinching = true;
      state.pageTurns?.cancel();
      const bounds = body.getBoundingClientRect();
      const zoom = state.imageZoom || 1;
      pinchAnchor = {
        bounds,
        x: (point.x - bounds.left + body.scrollLeft) / zoom,
        y: (point.y - bounds.top + body.scrollTop) / zoom,
      };
      return zoom;
    },
    preview(value, point) {
      const zoom = setZoom(value);
      body.scrollLeft = pinchAnchor.x * zoom - (point.x - pinchAnchor.bounds.left);
      body.scrollTop = pinchAnchor.y * zoom - (point.y - pinchAnchor.bounds.top);
    },
    finish(value) { state.imageZoom = setZoom(value); state.pinching = false; pinchAnchor = undefined; },
  });
  let pan;
  const down = event => {
    if (!event.isPrimary || state.tool !== 'read' || !body.querySelector('.facsimile')) return;
    if (state.imageZoom > 1.01 || body.dataset.layout === 'width') pan = [event.pointerId, event.clientX, event.clientY];
  };
  const move = event => {
    if (state.pinching || pan?.[0] !== event.pointerId) return;
    body.scrollBy(pan[1] - event.clientX, pan[2] - event.clientY);
    pan = [event.pointerId, event.clientX, event.clientY];
  };
  const up = () => { pan = undefined; };
  body.addEventListener('pointerdown', down);
  body.addEventListener('pointermove', move);
  body.addEventListener('pointerup', up);
  body.addEventListener('pointercancel', up);
  return () => {
    unpinch();
    body.removeEventListener('pointerdown', down);
    body.removeEventListener('pointermove', move);
    body.removeEventListener('pointerup', up);
    body.removeEventListener('pointercancel', up);
  };
}

export function tappedWord(x, y) {
  const caret = document.caretRangeFromPoint?.(x, y);
  const node = caret?.startContainer;
  const element = node?.parentElement?.closest('[data-text-offset], .page-text');
  if (!element || node.nodeType !== Node.TEXT_NODE) return;
  const prefix = document.createRange();
  prefix.setStart(element, 0);
  prefix.setEnd(node, caret.startOffset);
  const offset = prefix.toString().length;
  const text = element.textContent;
  const word = [...text.matchAll(/[\p{L}\p{N}]+(?:['\u2019-][\p{L}\p{N}]+)*/gu)]
    .find(match => offset >= match.index && offset <= match.index + match[0].length);
  if (!word) return;
  // A collapsed caret can report an empty rectangle at a line wrap.
  const glyph = node.textContent.length ? Math.min(caret.startOffset, node.textContent.length - 1) : 0;
  const hit = document.createRange();
  hit.setStart(node, glyph);
  hit.setEnd(node, Math.min(glyph + 1, node.textContent.length));
  if (![...hit.getClientRects()].some(rect =>
    x >= rect.left - 16 && x <= rect.right + 16 && y >= rect.top - 5 && y <= rect.bottom + 5)) return;
  const pdfPage = element.closest('[data-pdf-page]')?.dataset.pdfPage;
  return { offset: word.index + Number(element.dataset.textOffset || 0),
    spread: Boolean(element.closest('.spread-preview')), pdfPage: pdfPage === undefined ? undefined : Number(pdfPage) };
}

import {layoutChoices, readerSelect} from './interface.js';
import { attachTextPinch } from './text-pinch.js';
import { textOffsets } from './text-range.js';
import { dimensions } from './shelf.js';

export function createBookModel(book, front) {
  const model = document.createElement('span');
  model.className = 'inspection-model';
  model.dataset.binding = String((parseInt(book.id.slice(-2), 16) || 0) % 4);
  model.style.setProperty('--binding', book.color || ['#504158', '#285151', '#794737', '#40506b'][Number(model.dataset.binding)]);
  model.style.setProperty('--depth', dimensions(book).width + 'rem');
  for (const face of ['back', 'spine', 'fore', 'top', 'bottom', 'front']) {
    const side = document.createElement('span');
    side.className = 'inspection-face inspection-' + face;
    if (face === 'front') side.append(front);
    if (face === 'back') side.append(front.cloneNode(true));
    if (face === 'fore' || face === 'top' || face === 'bottom') {
      const leaves = document.createElement('span');
      leaves.className = 'inspection-leaves';
      side.append(leaves);
    }
    if (face === 'spine') {
      side.classList.add('spine');
      const title = document.createElement('span');
      title.className = 'spine-title';
      title.textContent = [book.series,book.title].filter(Boolean).join(' · ');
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
  container.replaceChildren(stage);
  let x = -8;
  let y = -20;
  let pointer;
  let distance = 0;
  stage.onclick = event => { if(distance>5) event.stopPropagation(); };
  function paint() {
    model.style.transform = `rotateX(${x}deg) rotateY(${y}deg)`;
  }
  stage.onpointerdown = event => {
    if (!event.isPrimary) return;
    distance = 0;
    pointer = [event.pointerId, event.clientX, event.clientY];
    stage.setPointerCapture(event.pointerId);
  };
  stage.onpointermove = event => {
    if (pointer?.[0] !== event.pointerId) return;
    distance += Math.hypot(event.clientX-pointer[1],event.clientY-pointer[2]);
    y += (event.clientX - pointer[1]) * .8;
    x = Math.max(-65, Math.min(65, x - (event.clientY - pointer[2]) * .6));
    pointer = [event.pointerId, event.clientX, event.clientY];
    paint();
  };
  stage.onlostpointercapture = () => { pointer = undefined; };
  paint();
}

export function installLayout(body, toolbar, state, refresh) {
  const actions = toolbar.querySelector('.reader-tool-actions');
  const initialLayout = layoutChoices.some(([id]) => id === state.book.readerLayout) ? state.book.readerLayout : 'width';
  body.dataset.layout = initialLayout;
  actions.insertAdjacentHTML('beforebegin',readerSelect('reader-layout','Page layout',layoutChoices,initialLayout));
  const layout = toolbar.querySelector('#reader-layout');
  body.dir = state.rtl ? 'rtl' : 'ltr';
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
  const offsets = textOffsets(element);
  const word = [...text.matchAll(/[\p{L}\p{N}\p{M}]+(?:['\u2019-][\p{L}\p{N}\p{M}]+)*/gu)]
    .find(match => {
      const end = match.index + match[0].length;
      if (offset < match.index - 1 || offset > end + 1) return false;
      const range = offsets.range(match.index, end);
      return range && [...range.getClientRects()].some(rect =>
        x >= rect.left && x <= rect.right && y >= rect.top - 3 && y <= rect.bottom + 3);
    });
  if (!word) return;
  const pdfPage = element.closest('[data-pdf-page]')?.dataset.pdfPage;
  return { offset: word.index + Number(element.dataset.textOffset || 0),
    spread: Boolean(element.closest('.spread-preview')), pdfPage: pdfPage === undefined ? undefined : Number(pdfPage) };
}

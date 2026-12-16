const clamp = (value, min, max) => Math.max(min, Math.min(value, max));
const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
const polygon = points => points.length < 3 ? 'inset(100%)' :
  `polygon(${points.map(([x, y]) => `${x.toFixed(2)}px ${y.toFixed(2)}px`).join(', ')})`;

// A fold cuts the sheet along the perpendicular bisector of the corner and its pulled position.
function clipHalf(points, distance, sign) {
  const result = [];
  for (let i = 0; i < points.length; i++) {
    const point = points[i];
    const next = points[(i + 1) % points.length];
    const here = distance(point);
    const there = distance(next);
    if (sign * here >= 0) result.push(point);
    if ((here < 0 && there > 0) || (here > 0 && there < 0)) {
      const t = here / (here - there);
      result.push([point[0] + (next[0] - point[0]) * t, point[1] + (next[1] - point[1]) * t]);
    }
  }
  return result;
}

function visibleSheet(body) {
  const surface = body.querySelector('.surface');
  if (!surface) return;
  const sheet = surface.getBoundingClientRect();
  const viewport = body.getBoundingClientRect();
  const left = Math.max(sheet.left, viewport.left);
  const top = Math.max(sheet.top, viewport.top);
  const width = Math.min(sheet.right, viewport.right) - left;
  const height = Math.min(sheet.bottom, viewport.bottom) - top;
  if (width < 12 || height < 12) return;
  return { surface, sheet, left, top, width, height };
}

function foldOrigin(frame, pointerY) {
  if (!frame || pointerY === undefined) return 'bottom';
  const y = pointerY - frame.top;
  const cornerDepth = Math.min(150, frame.height * .25);
  return y < cornerDepth ? 'top' : y > frame.height - cornerDepth ? 'bottom' : 'edge';
}

function createFold(body, frame, side, origin, loadPreview) {
  if (!frame) return;
  const { surface, sheet, left, top, width, height } = frame;
  const anchorY = origin === 'top' ? 0 : origin === 'bottom' ? height : height / 2;
  const map = ([x, y]) => [side === 1 ? x : width - x, y];
  const corners = [[0, 0], [width, 0], [width, height], [0, height]];
  const layer = document.createElement('div');
  layer.className = 'page-curl';
  layer.dataset.origin = origin;
  layer.setAttribute('aria-hidden', 'true');
  layer.innerHTML = '<div class="page-curl-sheet"><div class="page-curl-preview"></div><span></span></div><div class="page-curl-back"><div class="page-curl-print"></div><span></span></div>';
  Object.assign(layer.style, { left: left + 'px', top: top + 'px', width: width + 'px', height: height + 'px' });
  const [next, back] = layer.children;
  const print = back.firstElementChild;
  const copy = surface.cloneNode(true);
  copy.querySelectorAll('.ink,.pdf-word-layer').forEach(node => node.remove());
  const originalCanvas = surface.querySelector('canvas:not(.ink)');
  if (originalCanvas) copy.querySelector('canvas')?.getContext('2d').drawImage(originalCanvas, 0, 0);
  copy.classList.add('page-curl-copy');
  Object.assign(copy.style, { width: sheet.width + 'px', height: sheet.height + 'px',
    left: sheet.left - left + 'px', top: sheet.top - top + 'px' });
  print.append(copy);
  const bands = Array.from({ length: 10 }, (_, index) => {
    const band = document.createElement('div');
    band.className = 'page-curl-band';
    const light = Math.cos((index + .5) * Math.PI / 10);
    band.style.background = `color-mix(in srgb, var(--surface), ${light >= 0 ? 'white' : '#422d1a'} ${Math.abs(light) * 22}%)`;
    layer.append(band);
    return band;
  });
  const originalClip = surface.style.clipPath;
  body.append(layer);
  const preview = new AbortController();
  Promise.resolve().then(() => loadPreview(next.firstElementChild, preview.signal)).catch(() => {});

  function paint(pull, lift) {
    if (pull < .5) {
      layer.hidden = true;
      surface.style.clipPath = originalClip;
      return;
    }
    layer.hidden = false;
    const length = Math.hypot(pull, lift);
    const nx = pull / length;
    const ny = lift / length;
    const midX = width - pull / 2;
    const midY = anchorY - lift / 2;
    const distance = ([x, py]) => (x - midX) * nx + (py - midY) * ny;
    const covered = clipHalf(corners, distance, -1).map(map);
    const exposed = clipHalf(corners, distance, 1);
    const radius = Math.max(0, Math.min(24, pull * .14, (width * 2.08 - pull) * .18));
    const arc = Math.PI * radius;
    const reflected = clipHalf(exposed, point => distance(point) - arc, 1).map(point => {
      const offset = 2 * distance(point) - arc;
      return map([point[0] - nx * offset, point[1] - ny * offset]);
    });
    // Project successive strips of a half-cylinder along the fold normal.
    // The remaining flat sheet joins the curve with the same tangent.
    bands.forEach((band, index) => {
      const start = arc * index / bands.length;
      const end = arc * (index + 1) / bands.length;
      const strip = clipHalf(clipHalf(exposed, point => distance(point) - start, 1),
        point => distance(point) - end, -1);
      band.style.clipPath = polygon(strip.map(point => {
        const depth = distance(point);
        const offset = radius > 0 ? depth - radius * Math.sin(depth / radius) : 0;
        return map([point[0] - nx * offset, point[1] - ny * offset]);
      }));
    });
    surface.style.clipPath = polygon(covered.map(([x, ty]) => [x + left - sheet.left, ty + top - sheet.top]));
    next.style.clipPath = polygon(exposed.map(map));
    back.style.clipPath = polygon(reflected);
    const [shadowX, shadowY] = map([midX, midY]);
    const horizontal = nx * side;
    const angle = Math.atan2(ny, horizontal);
    const translate = 2 * (shadowX * horizontal + shadowY * ny) + arc;
    const shear = -2 * horizontal * ny;
    print.style.transform = `matrix(${1 - 2 * horizontal ** 2},${shear},${shear},${1 - 2 * ny ** 2},${translate * horizontal},${translate * ny})`;
    layer.style.setProperty('--fold-x', shadowX + 'px');
    layer.style.setProperty('--fold-y', shadowY + 'px');
    layer.style.setProperty('--fold-angle', angle + 'rad');
    layer.style.setProperty('--fold-shadow', clamp(pull * .27, 5, 104) + 'px');
  }

  return {
    width,
    paint,
    dragTo(start, x, y) {
      const outerX = side === 1 ? left + width : left;
      const distance = clamp((start.x - x) * side, 0, width * 1.35);
      // Accommodate a grip inside the margin without jumping to the pointer on pickup.
      const grip = Math.min(1, distance / Math.min(110, width * .35));
      const approach = grip * grip * (3 - 2 * grip);
      const inset = clamp((outerX - start.x) * side, 0, width * .22);
      const pull = distance + inset * approach;
      const cornerOffset = anchorY - clamp(start.y - top, 0, height);
      const liftLimit = Math.min(height, pull * 1.3);
      const lift = origin === 'edge' ? 0 : clamp(start.y - y + cornerOffset * approach, -liftLimit, liftLimit);
      paint(pull, lift);
      return { pull, lift };
    },
    swing(pull) {
      if (origin === 'edge') return 0;
      const taper = clamp((width * 2.08 - pull) / (.7 * width), 0, 1);
      return (origin === 'top' ? -1 : 1) * Math.min(height * .26, pull * .54) * taper;
    },
    remove() {
      preview.abort();
      layer.remove();
      surface.style.clipPath = originalClip;
    },
  };
}

export function attachPageTurns(body, { rtl, canInteract, canTurn, preview, commit, wordAt, doubleTapWord, centerTap, setTurning }) {
  let drag;
  let fold;
  let animation;
  let dragFrame;
  let pendingWord;
  const doubleTapMs = 320;
  const directionFor = side => side * (rtl ? -1 : 1);

  function clearWordTap() {
    clearTimeout(pendingWord?.timer);
    pendingWord = undefined;
  }

  function tapWord(word, event) {
    const first = pendingWord;
    clearWordTap();
    if (first && first.pointerType === event.pointerType &&
        first.section === word.section && first.offset === word.offset) {
      doubleTapWord(word);
      return;
    }
    // Only the single tap waits. A second tap seeks on pointerup, before
    // the reader controls can cover the word or shift the page.
    pendingWord = { ...word, pointerType: event.pointerType, released: event.timeStamp, timer: setTimeout(() => {
      pendingWord = undefined;
      if (canInteract() && !window.getSelection()?.toString()) centerTap();
    }, doubleTapMs) };
  }

  function releaseDrag() {
    const previous = drag;
    drag = undefined;
    if (dragFrame !== undefined) cancelAnimationFrame(dragFrame);
    dragFrame = undefined;
    if (previous && body.hasPointerCapture(previous.id)) body.releasePointerCapture(previous.id);
    return previous;
  }

  function cancel() {
    clearWordTap();
    releaseDrag();
    if (animation !== undefined) cancelAnimationFrame(animation);
    animation = undefined;
    fold?.remove();
    fold = undefined;
    body.classList.remove('curling-page');
    setTurning(false);
  }

  function beginFold(direction, frame, origin) {
    return createFold(body, frame, directionFor(direction), origin,
      (target, signal) => preview?.(direction, target, signal));
  }

  function settle(direction, point, pulled, completes = true) {
    if (completes && !canTurn(direction)) { cancel(); return; }
    if (!motion.matches && !fold) {
      const frame = visibleSheet(body);
      fold = beginFold(direction, frame, foldOrigin(frame, point?.y));
    }
    if (!fold) {
      if (completes) commit(direction);
      return;
    }
    setTurning(true);
    body.classList.add('curling-page');
    const start = performance.now();
    const end = completes ? fold.width * 2.08 : 0;
    const initialPull = pulled?.pull ?? 0;
    const duration = !completes ? 195 : pulled ? 280 - Math.min(.9, initialPull / end) * 110 : 440;

    const frame = now => {
      const time = clamp((now - start) / duration, 0, 1);
      const value = pulled ? 1 - Math.pow(1 - time, 2.6) : time * time * (3 - 2 * time);
      const pull = initialPull + (end - initialPull) * value;
      const lift = pulled ? pulled.lift * (1 - value) : fold.swing(pull);
      fold.paint(pull, lift);
      if (time < 1) animation = requestAnimationFrame(frame);
      else {
        if (completes && canTurn(direction)) Promise.resolve(commit(direction, true)).finally(cancel);
        else cancel();
      }
    };
    animation = requestAnimationFrame(frame);
  }

  function turn(direction, point) {
    if (canInteract() && animation === undefined && !drag && canTurn(direction)) commit(direction);
  }

  function onDown(event) {
    if (!event.isPrimary && event.pointerType === 'touch') { cancel(); return; }
    if (event.button !== 0 || !event.isPrimary || !canInteract() || animation !== undefined || drag) return;
    if (event.target.closest('a,button,input,select,textarea')) return;
    if (pendingWord) {
      if (event.timeStamp - pendingWord.released > doubleTapMs) clearWordTap();
      else clearTimeout(pendingWord.timer);
    }
    const bounds = body.getBoundingClientRect();
    const fraction = (event.clientX - bounds.left) / bounds.width;
    const side = fraction < .35 ? -1 : fraction > .65 ? 1 : 0;
    const frame = visibleSheet(body);
    const origin = foldOrigin(frame, event.clientY);
    const selected = Boolean(window.getSelection()?.toString());
    drag = { id: event.pointerId, x: event.clientX, y: event.clientY, started: event.timeStamp, side, frame, origin,
      threshold: event.pointerType === 'mouse' ? 5 : 8, samples: [{ x: event.clientX, time: performance.now() }],
      canDrag: !selected && (side !== 0 || event.pointerType !== 'mouse') };

  }

  function onMove(event) {
    if (event.pointerId !== drag?.id) return;
    if (!canInteract()) { cancel(); return; }
    const dx = event.clientX - drag.x;
    const dy = event.clientY - drag.y;
    const verticalLimit = drag.side && drag.origin !== 'edge' ? 1.8 : 1.1;
    if (!drag.direction && Math.abs(dy) > 20 && Math.abs(dy) > Math.abs(dx) * verticalLimit) { cancel(); return; }
    if (!drag.canDrag || (!drag.direction && Math.abs(dx) < drag.threshold)) return;
    const side = drag.side || (dx > 0 ? -1 : 1);
    const direction = directionFor(side);
    const inward = -dx * side;
    if (!drag.direction) {
      if (inward < drag.threshold || !canTurn(direction)) return;
      drag.direction = direction;
      if (event.isTrusted) body.setPointerCapture(drag.id);
      if (!motion.matches && drag.side && drag.origin !== 'edge') fold = beginFold(direction, drag.frame, drag.origin);
      body.classList.add('curling-page');
    }
    const time = performance.now();
    drag.samples.push({ x: event.clientX, time });
    while (drag.samples.length > 8 || time - drag.samples[0].time > 110) drag.samples.shift();
    drag.point = { x: event.clientX, y: event.clientY };
    if (fold && dragFrame === undefined) {
      dragFrame = requestAnimationFrame(() => {
        dragFrame = undefined;
        if (drag?.point) fold?.dragTo(drag, drag.point.x, drag.point.y);
      });
    }
  }

  function onUp(event) {
    if (event.pointerId !== drag?.id) return;
    const start = releaseDrag();
    if (!canInteract()) { cancel(); return; }
    const dx = event.clientX - start.x;
    const dy = event.clientY - start.y;
    if (start.direction) {
      const side = directionFor(start.direction);
      const distance = -dx * side;
      const width = start.frame?.width ?? body.clientWidth;
      const horizontalBias = start.side && start.origin !== 'edge' ? .65 : 1.08;
      const now = performance.now();
      const recent = start.samples.find(sample => now - sample.time >= 16 && now - sample.time <= 115);
      const speed = recent ? (recent.x - event.clientX) * side / (now - recent.time) : 0;
      const long = distance >= clamp(width * .12, 40, 76);
      const flick = distance >= 30 && speed > .45;
      const completes = (long || flick) && Math.abs(dx) > Math.abs(dy) * horizontalBias;
      if (fold) settle(start.direction, start, fold.dragTo(start, event.clientX, event.clientY), completes);
      else {
        cancel();
        if (completes) turn(start.direction, start);
      }
    } else if (Math.abs(dx) < 9 && Math.abs(dy) < 9) {
      // Measure contact time, independent of how late a busy WebView handles pointerup.
      if (event.timeStamp - start.started >= 600 || window.getSelection()?.toString()) return clearWordTap();
      const word = wordAt?.(event.clientX, event.clientY);
      if (word) return tapWord(word, event);
      clearWordTap();
      if (start.side) turn(directionFor(start.side), start);
      else centerTap();
    } else clearWordTap();
  }

  function cancelPointer(event) {
    if (event.pointerId === drag?.id) cancel();
  }

  function onLeave(event) {
    if (event.pointerId === drag?.id && !body.hasPointerCapture(event.pointerId)) cancel();
  }

  const events = {
    pointerdown: onDown, pointermove: onMove, pointerup: onUp,
    // Mouse double-click normally selects text before the second pointerup.
    mousedown: event => { if (pendingWord && event.detail > 1) event.preventDefault(); },
    keydown: clearWordTap,
    pointercancel: cancelPointer, pointerleave: onLeave,
    lostpointercapture: event => { if (event.target === body) cancelPointer(event); },
  };
  for (const [name, handler] of Object.entries(events)) body.addEventListener(name, handler);
  const outside = event => { if (pendingWord && !body.contains(event.target)) clearWordTap(); };
  document.addEventListener('pointerdown', outside, true);
  window.addEventListener('resize', cancel);
  return {
    turn,
    cancel,
    disconnect() {
      cancel();
      for (const [name, handler] of Object.entries(events)) body.removeEventListener(name, handler);
      document.removeEventListener('pointerdown', outside, true);
      window.removeEventListener('resize', cancel);
    },
  };
}

export function remainingTextRanges(strokes) {
  const remaining = new Map();
  const erased = new Set();
  // An erase applies to earlier markers only. A new highlight can reuse the
  // same text, and removing the erase stroke restores its earlier markers.
  for (let index = strokes.length - 1; index >= 0; index--) {
    const stroke = strokes[index];
    if (Array.isArray(stroke?.erasedRanges)) {
      for (const range of stroke.erasedRanges) erased.add(String(range));
    }
    if (Array.isArray(stroke?.ranges)) {
      remaining.set(stroke, stroke.ranges.filter(range => !erased.has(String(range))));
    }
  }
  return remaining;
}

function segmentHitsBox([ax, ay], [bx, by], box, radius) {
  const dx = bx - ax;
  const dy = by - ay;
  if (Math.max(ax, bx) + radius < box.left || Math.min(ax, bx) - radius > box.right
      || Math.max(ay, by) + radius < box.top || Math.min(ay, by) - radius > box.bottom) return false;

  let entry = 0;
  let exit = 1;
  for (const [start, change, min, max] of [[ax, dx, box.left, box.right], [ay, dy, box.top, box.bottom]]) {
    if (change === 0) {
      if (start < min || start > max) exit = -1;
      continue;
    }
    const a = (min - start) / change;
    const b = (max - start) / change;
    entry = Math.max(entry, Math.min(a, b));
    exit = Math.min(exit, Math.max(a, b));
  }
  if (entry <= exit) return true;

  const distanceToBox = ([x, y]) => Math.hypot(
    Math.max(box.left - x, 0, x - box.right),
    Math.max(box.top - y, 0, y - box.bottom),
  );
  if (distanceToBox([ax, ay]) <= radius || distanceToBox([bx, by]) <= radius) return true;
  const lengthSquared = dx * dx + dy * dy;
  if (lengthSquared === 0) return false;
  for (const x of [box.left, box.right]) {
    for (const y of [box.top, box.bottom]) {
      const t = Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / lengthSquared));
      if (Math.hypot(x - ax - t * dx, y - ay - t * dy) <= radius) return true;
    }
  }
  return false;
}

export function attachInk(canvas, book, page, settings, persist, text, fragment) {
  const context = canvas.getContext('2d');
  const strokes = book.ink[page] ||= [];
  let current;
  let pointer;
  const origin = fragment?.start ?? 0;
  const offsets = text && textOffsets(text);
  function boxes(start, end) {
    const range = offsets?.range(start, end);
    return range ? [...range.getClientRects()] : [];
  }

  function snapMarker(stroke) {
    if (!text || stroke.points.length < 2) return;
    const frame = canvas.getBoundingClientRect();
    const lineHeight = parseFloat(getComputedStyle(text).lineHeight) || 24;
    const points = stroke.points.filter((_, index, all) => index === all.length - 1 || index % Math.max(1, Math.floor(all.length / 1200)) === 0).map(([x, y]) => [x * frame.width + frame.left, y * frame.height + frame.top]);
    if (Math.max(...points.map(([x]) => x)) - Math.min(...points.map(([x]) => x)) < 14) return;
    const words = [];
    for (const match of text.textContent.matchAll(/\S+/gu)) {
      const end = match.index + match[0].length;
      const hits = boxes(match.index, end).some(box => {
        const center = (box.top + box.bottom) / 2;
        return points.some(([x, y], index) => {
          if (!index) return false;
          const [px, py] = points[index - 1];
          return Math.max(x, px) >= box.left && Math.min(x, px) <= box.right
            && Math.abs(center - y) < lineHeight * .53 && Math.abs(center - py) < lineHeight * .53;
        });
      });
      if (hits) words.push([match.index, end]);
    }
    if (!words.length) return;
    stroke.ranges = words.reduce((ranges, pair) => {
      const previous = ranges.at(-1);
      if (previous && /^\s+$/.test(text.textContent.slice(previous[1], pair[0]))) previous[1] = pair[1];
      else ranges.push(pair);
      return ranges;
    }, []).map(([start, end]) => [start + origin, end + origin]);
  }

  function eraseHighlights(stroke) {
    const length = offsets?.length;
    if (!length) return;
    const frame = canvas.getBoundingClientRect();
    const radius = stroke.width * Math.min(frame.width, frame.height) / 2;
    const points = stroke.points.map(([x, y]) => [x * frame.width + frame.left, y * frame.height + frame.top]);
    const erased = new Map();
    for (const ranges of remainingTextRanges(strokes).values()) {
      for (const range of ranges) {
        const [start, end] = range;
        const key = String(range);
        if (erased.has(key) || end <= origin || start >= origin + length) continue;
        const hit = boxes(Math.max(0, start - origin), Math.min(length, end - origin)).some(box =>
          points.some((p, index) => segmentHitsBox(points[index - 1] ?? p, p, box, radius)),
        );
        if (hit) erased.set(key, range);
      }
    }
    if (erased.size) stroke.erasedRanges = [...erased.values()];
  }

  function legacyStroke(stroke) {
    return fragment && stroke.anchor === undefined && !stroke.ranges?.length;
  }

  function yOnPage(stroke, y) {
    return legacyStroke(stroke) ? (y * fragment.legacyHeight - fragment.legacyOffset) / canvas.clientHeight : y;
  }

  function visible(stroke) {
    if (!fragment) return true;
    if (stroke.ranges?.length) return stroke.ranges.some(([start, end]) => start < fragment.end && end > origin);
    if (stroke.anchor !== undefined) {
      return stroke.anchor >= origin && (stroke.anchor < fragment.end || fragment.start === fragment.end);
    }
    let beforeBottom = false;
    let afterTop = false;
    for (const [, y] of stroke.points) {
      const position = yOnPage(stroke, y);
      beforeBottom ||= position <= 1;
      afterTop ||= position >= 0;
      if (beforeBottom && afterTop) return true;
    }
    return false;
  }

  function draw() {
    const width = canvas.clientWidth;
    const height = canvas.clientHeight;
    const scale = Math.min(devicePixelRatio || 1, 2, 4096 / Math.max(width, height, 1));
    canvas.width = Math.max(1, Math.round(width * scale));
    canvas.height = Math.max(1, Math.round(height * scale));
    const unit = Math.min(canvas.width, canvas.height);
    const textRanges = text && remainingTextRanges(strokes);
    for (const stroke of [...strokes, ...(current ? [current] : [])]) {
      if (!visible(stroke)) continue;
      context.globalCompositeOperation = stroke.tool === 'eraser' ? 'destination-out' : 'source-over';
      context.globalAlpha = stroke.tool === 'marker' ? 0.36 : stroke.tool === 'pencil' ? 0.72 : 1;
      if (stroke.ranges?.length && text) {
        const frame = canvas.getBoundingClientRect();
        context.fillStyle = stroke.color;
        for (const [start, end] of textRanges.get(stroke) ?? []) {
          for (const box of boxes(Math.max(0, start - origin), Math.min(offsets?.length ?? 0, end - origin))) {
            context.fillRect((box.left - frame.left) * scale, (box.top - frame.top) * scale,
              box.width * scale, box.height * scale);
          }
        }
        continue;
      }
      context.strokeStyle = stroke.color;
      context.lineWidth = stroke.width * (legacyStroke(stroke) ? Math.min(canvas.width, fragment.legacyHeight * scale) : unit);
      context.lineJoin = context.lineCap = 'round';
      context.beginPath();
      const [first, ...rest] = stroke.points;
      const firstY = yOnPage(stroke, first[1]) * canvas.height;
      context.moveTo(first[0] * canvas.width, firstY);
      if (!rest.length) context.lineTo(first[0] * canvas.width + 0.01, firstY);
      for (const [x, y] of rest) context.lineTo(x * canvas.width, yOnPage(stroke, y) * canvas.height);
      context.stroke();
    }
  }
  function point(event) {
    const bounds = canvas.getBoundingClientRect();
    return [(event.clientX - bounds.left) / bounds.width, (event.clientY - bounds.top) / bounds.height];
  }
  canvas.onpointerdown = event => {
    const { tool, color, size, stylus } = settings();
    if (pointer !== undefined || event.button !== 0 || (stylus && event.pointerType !== 'pen')) return;
    event.preventDefault();
    pointer = event.pointerId;
    canvas.setPointerCapture(pointer);
    const unit = Math.min(canvas.clientWidth, canvas.clientHeight) || 1;
    const strokeSize = tool === 'pencil' ? size * 0.62 : tool === 'marker' ? Math.max(12, size) : size;
    current = { tool, color, width: strokeSize / unit, points: [point(event)] };
    if (fragment) current.anchor = origin;
    draw();
  };
  canvas.onpointermove = event => {
    if (event.pointerId !== pointer) return;
    for (const sample of event.getCoalescedEvents?.().length ? event.getCoalescedEvents() : [event]) {
      current.points.push(point(sample));
    }
    draw();
  };
  canvas.onpointerup = canvas.onlostpointercapture = event => {
    if (event.pointerId !== pointer) return;
    if (event.type === 'pointerup') {
      const end = point(event);
      const last = current.points.at(-1);
      if (end[0] !== last[0] || end[1] !== last[1]) current.points.push(end);
    }
    if (current.tool === 'marker') snapMarker(current);
    if (current.tool === 'eraser') eraseHighlights(current);
    strokes.push(current);
    current = pointer = undefined;
    draw();
    persist();
  };
  canvas.onpointercancel = () => {
    current = pointer = undefined;
    draw();
  };
  const observer = new ResizeObserver(draw);
  observer.observe(canvas);
  return {
    disconnect: () => observer.disconnect(),
    undo() {
      const index = strokes.findLastIndex(visible);
      if (index >= 0) {
        strokes.splice(index, 1);
        draw();
        persist();
      }
    },
  };
}
import { textOffsets } from './text-range.js';


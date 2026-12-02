export function attachTextPinch(body, { canPinch, start, preview, finish }) {
  const pointers = new Map();
  let gesture;
  const distance = () => {
    const [first, second] = pointers.values();
    return Math.max(1, Math.hypot(first.x - second.x, first.y - second.y));
  };
  const midpoint = () => {
    const [first, second] = pointers.values();
    return { x: (first.x + second.x) / 2, y: (first.y + second.y) / 2 };
  };
  const position = event => ({ x: event.clientX, y: event.clientY });
  function down(event) {
    if (event.pointerType !== 'touch' || !canPinch() || pointers.size >= 2) return;
    pointers.set(event.pointerId, position(event));
    if (pointers.size === 2) gesture = { start: distance(), size: start(midpoint()), ratio: 1 };
  }
  function move(event) {
    if (!pointers.has(event.pointerId)) return;
    pointers.set(event.pointerId, position(event));
    if (!gesture || pointers.size !== 2) return;
    gesture.ratio = distance() / gesture.start;
    preview(gesture.size * gesture.ratio, midpoint());
  }
  function end(event) {
    if (!pointers.delete(event.pointerId) || !gesture) return;
    if (event.type === 'pointercancel') gesture.cancelled = true;
    if (pointers.size) return;
    const { size, ratio, cancelled } = gesture;
    gesture = undefined;
    finish(cancelled || Math.abs(ratio - 1) < .035 ? size : size * ratio);
  }
  body.addEventListener('pointerdown', down, { capture: true, passive: true });
  body.addEventListener('pointermove', move, { capture: true, passive: true });
  body.addEventListener('pointerup', end, { capture: true, passive: true });
  body.addEventListener('pointercancel', end, { capture: true, passive: true });
  return () => {
    body.removeEventListener('pointerdown', down, true);
    body.removeEventListener('pointermove', move, true);
    body.removeEventListener('pointerup', end, true);
    body.removeEventListener('pointercancel', end, true);
  };
}

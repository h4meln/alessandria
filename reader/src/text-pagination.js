import { textOffsets } from './text-range.js';

export function renderText(element, value, styles, start = 0, end = value.length) {
  element.textContent = '';
  let cursor = start;
  for (const run of styles ?? []) {
    if (run.pageBreak) continue;
    if (run.lineBreak) {
      if (run.start > start && run.start < end) {
        if (cursor < run.start) element.append(value.slice(cursor, run.start));
        element.append(document.createElement('br'));
        cursor = run.start;
      }
      continue;
    }
    const from = Math.max(start, run.start);
    const to = Math.min(end, run.end);
    if (to <= from) continue;
    if (cursor < from) element.append(value.slice(cursor, from));
    const span = document.createElement('span');
    span.className = run.className;
    span.textContent = value.slice(from, to);
    element.append(span);
    cursor = to;
  }
  if (cursor < end) element.append(value.slice(cursor, end));
}

const frame = () => new Promise(resolve => requestAnimationFrame(resolve));

function splitSection(element, value, styles, section, height) {
  renderText(element, value, styles);
  const style = getComputedStyle(element);
  const paddingTop = parseFloat(style.paddingTop);
  const paddingBottom = parseFloat(style.paddingBottom);
  const lineHeight = parseFloat(style.lineHeight);
  const linesPerPage = Math.max(1, Math.floor((height - paddingTop - paddingBottom + .25) / lineHeight));
  const legacyHeight = element.getBoundingClientRect().height;
  const range = document.createRange();
  const offsets = textOffsets(element);
  const topAt = offset => {
    return offsets.range(offset, offset + 1, range).getBoundingClientRect().top;
  };
  const firstTop = offsets.length ? topAt(0) : 0;
  const lineAt = offset => Math.round((topAt(offset) - firstTop) / lineHeight);
  const pages = [];
  const boundaries = (styles ?? []).filter(run => run.pageBreak).map(run => run.start);
  let boundary = 0;
  let start = 0;
  do {
    const firstLine = offsets.length ? lineAt(start) : 0;
    const nextLine = firstLine + linesPerPage;
    let low = start + 1;
    let high = value.length;
    while (low < high) {
      const mid = Math.floor((low + high) / 2);
      if (lineAt(mid) < nextLine) low = mid + 1;
      else high = mid;
    }
    let end = Math.min(value.length, low);
    while (boundary < boundaries.length && boundaries[boundary] <= start) boundary++;
    if (boundary < boundaries.length) end = Math.min(end, boundaries[boundary]);
    if (end < value.length && end > start + 1 && /[\udc00-\udfff]/u.test(value[end])) end--;
    if (!/\S/u.test(value.slice(end))) end = value.length;
    pages.push({ section, start, end, legacyHeight, legacyOffset: firstLine * lineHeight });
    start = end;
  } while (start < value.length);
  return pages;
}

export async function paginateText(body, sectionCount, getText, getStyles, signal) {
  const bodyStyle = getComputedStyle(body);
  const height = Math.max(1, body.clientHeight - parseFloat(bodyStyle.paddingTop) - parseFloat(bodyStyle.paddingBottom));
  const columns = body.dataset.layout === 'spread' ? 2 : 1;
  const width = Math.max(1, (body.clientWidth - parseFloat(bodyStyle.paddingLeft) - parseFloat(bodyStyle.paddingRight)) / columns);
  const layout = document.createElement('div');
  layout.className = 'surface text-measure';
  layout.style.width = body.dataset.layout === 'width' ? width + 'px' : `min(${width}px, var(--reading-width))`;
  layout.setAttribute('aria-hidden', 'true');
  const text = document.createElement('div');
  text.className = 'page-text';
  layout.append(text);
  body.append(layout);
  const pages = [];
  let deadline = performance.now() + 16;
  try {
    for (let section = 0; section < sectionCount; section++) {
      signal.throwIfAborted();
      const value = getText(section);
      if (typeof value === 'string') pages.push(...splitSection(text, value, getStyles(section), section, height));
      else pages.push({ section, start: 0, end: 0 });
      if (performance.now() >= deadline && section + 1 < sectionCount) {
        await frame();
        deadline = performance.now() + 16;
      }
    }
    return { pages, height };
  } finally {
    layout.remove();
  }
}

export function pageAtAnchor(pages, section, offset = 0) {
  let low = 0;
  let high = pages.length;
  while (low < high) {
    const mid = Math.floor((low + high) / 2);
    const page = pages[mid];
    if (page.section > section || page.section === section && page.start > offset) high = mid;
    else low = mid + 1;
  }
  return Math.max(0, low - 1);
}

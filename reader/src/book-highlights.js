import { icon } from './interface.js';
import { remainingTextRanges } from './ink.js';

export const hasTextSections = book => book.kind === 'text' || book.kind === 'epub';

export function savedRanges(ink) {
  const ranges = [];
  for (const [key, strokes] of Object.entries(ink || {})) {
    const page = Number(key);
    if (!Number.isInteger(page) || page < 0 || !Array.isArray(strokes)) continue;
    for (const [stroke, visibleRanges] of remainingTextRanges(strokes)) {
      for (const segment of visibleRanges) {
        if (!Array.isArray(segment)) continue;
        const [start, end] = segment;
        if (!Number.isInteger(start) || !Number.isInteger(end) || start < 0 || end <= start) continue;
        ranges.push({ page, start, end, color: stroke.color });
      }
    }
  }
  return ranges.sort((a, b) => a.page - b.page || a.start - b.start || a.end - b.end);
}

export function createBookHighlights(dialog) {
  const bookTitle = dialog.querySelector('.highlights-book');
  const status = dialog.querySelector('.highlights-status');
  const list = dialog.querySelector('.highlight-list');
  let generation = 0;

  dialog.addEventListener('close', () => {
    if (dialog.open) return;
    generation++;
    list.replaceChildren();
  });

  async function open(book, loadText, navigate, pageFor) {
    const ticket = ++generation;
    const ranges = savedRanges(book.ink);
    status.textContent = '';
    list.replaceChildren();
    bookTitle.textContent = book.title;
    dialog.scrollTop = 0;
    dialog.showModal();
    if (!ranges.length) {
      status.textContent = 'Draw across text with the highlighter to save a phrase.';
      return;
    }
    status.textContent = 'Loading highlights…';
    try {
      const pageText = await loadText();
      if (generation !== ticket || !dialog.open) return;
      const items = document.createDocumentFragment();
      let count = 0;
      for (const range of ranges) {
        const value = pageText(range.page);
        if (typeof value !== 'string' || range.start >= value.length) continue;
        const end = Math.min(range.end, value.length);
        const quote = value.slice(range.start, end).replace(/\s+/gu, ' ').trim();
        if (!quote) continue;
        const item = document.createElement('li');
        const button = document.createElement('button');
        button.type = 'button';
        const color = document.createElement('span');
        color.className = 'highlight-color';
        color.setAttribute('aria-hidden', 'true');
        if (typeof range.color === 'string') color.style.setProperty('--swatch', range.color);
        const content = document.createElement('span');
        const phrase = document.createElement('span');
        phrase.className = 'highlight-phrase';
        phrase.textContent = quote;
        content.append(phrase);
        if (pageFor) {
          const location = document.createElement('small');
          location.textContent = 'Page ' + (pageFor(range) + 1);
          content.append(location);
        }
        const arrow = document.createElement('span');
        arrow.innerHTML = icon('next');
        button.append(color, content, arrow);
        button.onclick = () => {
          dialog.close();
          navigate({ ...range, end });
        };
        item.append(button);
        items.append(item);
        count++;
      }
      list.replaceChildren(items);
      status.textContent = count ? count + (count === 1 ? ' saved phrase' : ' saved phrases')
        : 'Draw across text with the highlighter to save a phrase.';
    } catch {
      if (generation === ticket && dialog.open) status.textContent = 'Could not load highlights for this book.';
    }
  }

  return { open };
}

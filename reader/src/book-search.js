const batchSize = 30;
const highlightName = 'alessandria-book-match';

const escapePattern = value => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const compactText = value => value.replace(/\s+/gu, ' ');

export function findMatches(query, pageCount, pageText, resultPage) {
  const pattern = new RegExp(query.split(/\s+/u).map(escapePattern).join('\\s+'), 'giu');
  const matches = [];
  const seen = new Set();
  for (let page = 0; page < pageCount; page++) {
    const value = pageText(page);
    if (typeof value !== 'string') continue;
    for (const found of value.matchAll(pattern)) {
      const start = found.index;
      const end = start + found[0].length;
      const displayPage = resultPage({ page, start, end });
      if (seen.has(displayPage)) continue;
      seen.add(displayPage);
      matches.push({
        page, start, end, displayPage,
        before: (start > 44 ? '…' : '') + compactText(value.slice(Math.max(0, start - 44), start)).trimStart(),
        match: compactText(found[0]),
        after: compactText(value.slice(end, end + 66)).trimEnd() + (end + 66 < value.length ? '…' : ''),
      });
    }
  }
  return matches;
}

export function createBookSearch(dialog) {
  const form = dialog.querySelector('form');
  const input = form.elements.query;
  const status = dialog.querySelector('.book-search-status');
  const results = dialog.querySelector('.book-search-results');
  const more = dialog.querySelector('#more-book-matches');
  const scroller = dialog.querySelector('.book-search-scroll');
  let context;
  let previousBook;
  let matches = [];
  let shown = 0;

  function showBatch() {
    const next = Math.min(shown + batchSize, matches.length);
    for (const result of matches.slice(shown, next)) {
      const item = document.createElement('li');
      const button = document.createElement('button');
      button.type = 'button';
      const page = document.createElement('strong');
      page.textContent = 'Page ' + (result.displayPage + 1);
      const snippet = document.createElement('span');
      const match = document.createElement('mark');
      match.textContent = result.match;
      snippet.append(result.before, match, result.after);
      button.append(page, snippet);
      button.onclick = () => {
        const openPage = context.openPage;
        dialog.close();
        openPage(result);
      };
      item.append(button);
      results.append(item);
    }
    shown = next;
    more.hidden = shown === matches.length;
  }

  function search() {
    const query = input.value.trim();
    matches = query ? findMatches(query, context.pageCount, context.pageText, context.resultPage) : [];
    shown = 0;
    results.replaceChildren();
    scroller.scrollTop = 0;
    status.textContent = !query ? '' : matches.length === 0 ? 'No matching pages.'
      : `${matches.length} matching ${matches.length === 1 ? 'page' : 'pages'}`;
    showBatch();
  }

  form.onsubmit = event => {
    event.preventDefault();
    search();
  };
  input.oninput = () => { if (!input.value) search(); };
  more.onclick = () => {
    const firstNew = shown;
    showBatch();
    results.children[firstNew]?.firstElementChild.focus();
  };
  dialog.addEventListener('keydown', event => {
    if (event.key !== 'Escape') return;
    event.preventDefault();
    dialog.close();
  });
  dialog.addEventListener('close', () => {
    if (dialog.open) return;
    context = undefined;
    matches = [];
    results.replaceChildren();
  });

  return {
    open(bookId, pageCount, pageText, openPage, resultPage = match => match.page) {
      if (bookId !== previousBook) input.value = '';
      previousBook = bookId;
      context = { pageCount, pageText, openPage, resultPage };
      search();
      dialog.showModal();
      input.focus({ preventScroll: true });
      input.select();
    },
  };
}

export function revealBookMatch(scroller, text, match) {
  const range = text && textOffsets(text).range(match.start, match.end);
  if (!range) return;
  if (scroller) scroller.scrollTop += range.getBoundingClientRect().top - scroller.getBoundingClientRect().top - scroller.clientHeight * .27;
  if (globalThis.CSS?.highlights && globalThis.Highlight) {
    CSS.highlights.set(highlightName, new Highlight(range));
    return () => CSS.highlights.delete(highlightName);
  }
}
import { textOffsets } from './text-range.js';


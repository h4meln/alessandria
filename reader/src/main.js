import { openingAudioWindow, playbackAudioWindow } from './opening-audio.js';
import { createActivityPanel } from './activity.js';
import './style.css';
import './library-polish.css';
import './reading-polish.css';
import './immersive.css';
import './dialog-polish.css';
import './linked-audiobook.css';
import './book-search.css';
import './book-highlights.css';
import './page-turn.css';
import './reader-layout.css';
import './material.css';
import { createBookModel, showBookModel, installLayout, tappedWord } from './reader-layout.js';
import { textOffsets } from './text-range.js';
import { folderFile, folderDocumentUrl, openFolderBook } from './folder-books.js';
import { allBooks, openFiles, openComicPage, saveBook, addBook, addFolderBooks, addComic, copyFolderBook, removeBook } from './storage.js';
import { importItems, epubPages, epubCover, plainPages, imageBlob, extension, isCoverFile, isDocumentFile, parentPath, kindOf } from './formats.js';
import { attachInk } from './ink.js';
import { interfaceHtml, formatOptions, sortOptions, icon, iconButton, pageTools, readingAppearance } from './interface.js';
import { transcribeOnDevice } from './device-transcription.js';
import { matchAudiobook, timedPassageWords, alignTimedWords, orderedCues, narrationClock, adaptiveSampling, assessAudioSample, createTimedWordAligner, estimateNarrationGap, calibrateWindow, guideNarration, narrationAhead, verifyNarrationWindow } from './audiobook-alignment.js';
import { packShelves, shelfGestures } from './shelf.js';
import { groupLibrary, attachFolderPaging } from './folder-shelves.js';
import { createBookSearch, revealBookMatch } from './book-search.js';
import { createBookHighlights, hasTextSections } from './book-highlights.js';
import { pageAtAnchor, paginateText, renderText } from './text-pagination.js';
import { attachTextPinch } from './text-pinch.js';
import { attachPageTurns } from './page-turn.js';

const $ = id => document.getElementById(id);
const app = $('app');
const native = location.hostname === 'alessandria.local';
const deviceAvailable = Boolean(window.AndroidWhisper);
let deviceHardware;
try { deviceHardware = JSON.parse(window.AndroidWhisper.hardware()); } catch { /* Browser or older native host. */ }
const audioPresets = [512, 1024, 2048];
const defaults = { depth: 3, maxAudioMiB: deviceHardware?.recommended || 512, whisperBackend: 'auto', resume: false, rtl: true, auto: deviceAvailable, endpoint: '', token: '', language: '',
  theme: 'paper', stylus: false, sort: 'recent', scaleSpines: true, engine: deviceAvailable ? 'device' : 'server' };
const sortLabels = new Map(sortOptions);
const allFormats = formatOptions.map(([key]) => key);
let settings;
try {
  const old = JSON.parse(localStorage.settings || '{}');
  settings = { ...defaults, formats: allFormats, ...old };
  delete settings.layout;
  if (!sortLabels.has(settings.sort)) settings.sort = defaults.sort;
  settings.maxAudioMiB = audioPresets.find(size => size >= settings.maxAudioMiB) || 2048;
  if (!old.engine && old.endpoint) settings.engine = 'server';
} catch { settings = { ...defaults, formats: allFormats }; }
let books = [];
let active;
let generation = 0;
let pageCleanup = () => {};
let importBusy = false;
let scanningFolder = false;
let browserRefreshSource;
let shelfUpdate;
function showImportedBooks() {
  if (shelfUpdate) return;
  shelfUpdate = setTimeout(() => {
    shelfUpdate = undefined;
    if (!active && !document.querySelector('dialog[open]')) renderLibrary();
  }, 120);
}
const jobs = new Set();
const previews = new Map();
const audioProgress = new Map();
let transcriptionQueue = Promise.resolve();
const kinds = { audio: 'Audiobook', epub: 'EPUB', text: 'Book', pdf: 'PDF', manga: 'Manga' };
const isImageBook = book => book.kind === 'manga' &&
  (book.imageOnly ?? (book.pageCount === 1 && extension(book.filename) !== 'cbz'));
const bookKind = book => isImageBook(book) ? 'Image' : kinds[book.kind];
function sourceParts(book) {
  if (!book.sourceKey) return [];
  try {
    const parts = JSON.parse(book.sourceKey);
    return Array.isArray(parts) ? parts : [];
  } catch { return []; }
}
const sourceDirectory = (source, directory) => JSON.stringify([source, directory]);
function importedEbookDirectories() {
  const editions = new Map();
  for (const book of books) {
    if (book.kind !== 'epub') continue;
    const [source, path] = sourceParts(book);
    if (!source || !path) continue;
    const directory = sourceDirectory(source, parentPath(path));
    editions.set(directory, editions.has(directory) ? null : book);
  }
  return editions;
}
function libraryBooks() {
  const editions = importedEbookDirectories();
  return books.filter(book => {
    if (!isImageBook(book)) return true;
    const [source, directory, origin] = sourceParts(book);
    return origin !== 'images' || !editions.has(sourceDirectory(source, directory));
  });
}
const bookIcons = { audio: 'audio', epub: 'book', text: 'book', pdf: 'file', manga: 'manga' };
const colors = ['#865643', '#395a50', '#5d506a', '#59653d', '#335b73', '#8f633c'];
const clock = seconds => {
  const value = Math.floor(Number.isFinite(seconds) ? seconds : 0);
  return value >= 3600 ? new Date(value * 1000).toISOString().slice(11, 19) :
    new Date(value * 1000).toISOString().slice(14, 19);
};
let noticeTimer;
const notice = (value = '', error = false, duration = 0) => {
  clearTimeout(noticeTimer);
  $('notice').textContent = value;
  $('notice').classList.toggle('error', error);
  if (duration) noticeTimer = setTimeout(() => notice(), duration);
};
const report = error => notice(error.message || String(error), true);
const persist = book => saveBook(book).catch(report);
const theme = () => {
  document.documentElement.dataset.theme = settings.theme;
  window.AndroidLibraryWork?.setChromeTheme(settings.theme === 'dark');
};

app.innerHTML = interfaceHtml;
for (const dialog of app.querySelectorAll('dialog')) {
  if ('closedBy' in dialog) {
    dialog.closedBy = 'any';
    continue;
  }
  const outside = event => {
    const { left, top, right, bottom } = dialog.getBoundingClientRect();
    return event.target === dialog && (event.clientX < left || event.clientX > right
      || event.clientY < top || event.clientY > bottom);
  };
  let pressedOutside = false;
  dialog.addEventListener('pointerdown', event => { pressedOutside = outside(event); });
  dialog.addEventListener('pointercancel', () => { pressedOutside = false; });
  dialog.addEventListener('click', event => {
    if (pressedOutside && outside(event)) dialog.close();
    pressedOutside = false;
  });
}
const activity = createActivityPanel({
  books: () => libraryBooks().filter(book => book.opened && !book.readingHidden).sort((a, b) => b.opened - a.opened),
  cover,
  position: activityReadingPosition,
  resume: book => openBook(book).catch(report),
  clear: clearActivityReadingPosition,
  remove: hideFromReadingActivity,
});
const bookSearch = createBookSearch($('book-search'));
const bookHighlights = createBookHighlights($('highlights'));
window.stopBackgroundOperations = () => {
  activity.stop('folder');
  for (const book of books) if (book.pendingTranscription === 'server') activity.stop(book.id);
};

theme();

let filter = 'all';
let tag = '';
let folderSources = [];
try {
  const savedSources = JSON.parse(localStorage.folderSources || '[]');
  if (Array.isArray(savedSources)) folderSources = savedSources;
} catch { /* No saved folders. */ }
let selectedFolder = localStorage.shelfFolder ?? '';
let shelfFolders = [];
let shownFolder;
let detailsBook;
const preparedShelves = new Map();
const tagShelf = Symbol('tagShelf');
const cancelFolderSwipe = attachFolderPaging($('shelf-scroll'), moveShelfFolder, () => Boolean(tag));
const clearShelfPreview = shelfGestures($('shelves'), cancelFolderSwipe);
$('shelf-previous-folder').onclick = () => moveShelfFolder(-1);
$('shelf-next-folder').onclick = () => moveShelfFolder(1);
let shelfWidth;
new ResizeObserver(() => {
  const width = $('shelves').clientWidth;
  if (width && width !== shelfWidth) {
    shelfWidth = width;
    if (!document.querySelector('dialog[open]')) renderLibrary();
  }
}).observe($('shelves'));
let measuring = Promise.resolve();
const measured = new Set();
function measureBook(book) {
  if ((book.pageCount && (book.kind !== 'epub' || book.cover || book.coverChecked)) || measured.has(book.id) || book.kind === 'audio') return;
  measured.add(book.id);
  measuring = measuring.then(async () => {
    const storage = await openFiles(book.id);
    if (storage?.pageOrder) {
      book.pageCount ||= storage.pageOrder.length;
      return;
    }
    if (!storage?.files?.length) return;
    const blob = storage.files[0];
    let count = book.pageCount;
    if (book.kind === 'epub' && !book.cover && !book.coverChecked) {
      book.cover = await epubCover(blob).catch(() => undefined);
      book.coverChecked = true;
    }
    if (count) { if (books.includes(book)) await persist(book); return; }
    if (book.kind === 'manga') count = storage.files.length;
    else if (blob.size <= 48 * 1024 * 1024) {
      if (book.kind === 'pdf') {
        const pdf = await loadPdf();
        const task = pdf.getDocument({ data: new Uint8Array(await blob.arrayBuffer()), isEvalSupported: false });
        try { count = (await task.promise).numPages; }
        finally { await task.destroy(); }
      } else count = (book.kind === 'epub' ? await epubPages(blob) : await plainPages(book.filename, blob)).length;
    }
    if (!count || !books.includes(book) || book.pageCount) return;
    book.pageCount = count;
    await persist(book);
  }).catch(() => { /* An unreadable or locked book can still be identified when opened. */ });
}
function refreshMeasuredShelf() {
  measuring.then(() => {
    if (!active && !document.querySelector('dialog[open]')) renderLibrary();
  });
}
function prunePreparedShelves(keep = []) {
  for (const [id, shelf] of preparedShelves) {
    if (keep.includes(id)) continue;
    shelf.coverUrls.forEach(url => URL.revokeObjectURL(url));
    preparedShelves.delete(id);
  }
}
function cover(book, coverUrls) {
  const art = document.createElement('span');
  art.className = 'cover';
  art.style.setProperty('--cover', book.color);
  if (book.cover) {
    const image = document.createElement('img');
    image.alt = '';
    image.src = URL.createObjectURL(book.cover);
    coverUrls?.push(image.src);
    art.append(image);
  } else {
    art.classList.add('generated-cover');
    const small = document.createElement('small');
    small.textContent = bookKind(book);
    const lettering = document.createElement('span');
    lettering.className = 'cover-lettering';
    const title = document.createElement('strong');
    title.textContent = book.title;
    lettering.append(title);
    if (book.author) {
      const author = document.createElement('span');
      author.textContent = book.author;
      lettering.append(author);
    }
    art.append(small, lettering);
  }
  const imprint = document.createElement('span');
  imprint.className = 'cover-imprint';
  imprint.innerHTML = icon(bookIcons[book.kind]);
  art.append(imprint);
  return art;
}

const alphabet = new Intl.Collator(undefined, { numeric: true, sensitivity: 'base' });
const byTitle = (a, b) => alphabet.compare(a.title, b.title);
const newest = (a, b) => b.created - a.created;
const pageTotal = book => book.kind === 'audio' ? 0 : (book.spinePages || book.pageCount || 0);
const bookOrders = {
  recent: (a, b) => (b.opened || b.created) - (a.opened || a.created),
  'title-asc': byTitle,
  'title-desc': (a, b) => byTitle(b, a),
  author: (a, b) => Number(!a.author.trim()) - Number(!b.author.trim()) || alphabet.compare(a.author, b.author),
  added: newest,
  pages: (a, b) => pageTotal(b) - pageTotal(a),
};

function chooseShelfFolder(id) {
  selectedFolder = id;
  localStorage.shelfFolder = id;
}

function shelfSections(root, folders) {
  const sections = [{ name: '', books: new Set(root.books) }];
  const byId = new Map(folders.map(folder => [folder.id, folder]));
  const children = new Map(folders.filter(folder => folder.parentId === root.id)
    .sort((a, b) => alphabet.compare(a.name, b.name))
    .map(folder => [folder.id, { name: folder.name, books: new Set() }]));
  for (const folder of folders) {
    let ancestor = folder;
    while (ancestor?.parentId != null && ancestor.parentId !== root.id) ancestor = byId.get(ancestor.parentId);
    if (!ancestor || ancestor.parentId !== root.id) continue;
    const section = children.get(ancestor.id);
    for (const book of folder.books) section.books.add(book);
  }
  return [...sections, ...children.values()].filter(section => section.books.size);
}

function moveShelfFolder(direction) {
  if (tag) return false;
  const next = shelfFolders[shelfFolders.indexOf(shownFolder) + direction];
  if (!next) return false;
  chooseShelfFolder(next.id);
  $('shelf-scroll').scrollTop = 0;
  renderLibrary({ reuseShelves: true });
  if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
    const shelves = $('shelves');
    shelves.getAnimations().forEach(animation => animation.cancel());
    shelves.animate([{ opacity: .55, transform: `translateX(${direction * 20}px)` }, { opacity: 1, transform: 'none' }],
      { duration: 190, easing: 'ease-out' });
  }
  return true;
}

function renderLibrary({ reuseShelves = false } = {}) {
  if (!reuseShelves) prunePreparedShelves();
  const query = $('search').value.trim().toLowerCase();
  const sortLabel = 'Sort library: ' + sortLabels.get(settings.sort);
  $('sort-open').title = sortLabel;
  $('sort-open').setAttribute('aria-label', sortLabel);
  const collection = libraryBooks().filter(book => !choosingLinkFor || ['pdf', 'epub', 'text'].includes(book.kind));
  const allTags = [...new Set(collection.flatMap(book => book.tags))].sort();
  if (!allTags.includes(tag)) tag = '';
  if (!$('manage').open) {
    $('tag-filter').replaceChildren(new Option('All tags', ''), ...allTags.map(value => new Option(value, value)));
    $('tag-filter').value = tag;
    renderTagFilters(allTags);
  }
  const matches = collection.filter(book => {
    const includesQuery = [book.title, book.author, ...book.tags].some(value => value.toLowerCase().includes(query));
    const includesFilter = filter === 'all' || (book.kind === filter && !isImageBook(book)) || (filter === 'favorite' && book.favorite)
      || (filter === 'book' && ['pdf', 'text', 'epub'].includes(book.kind)) || (filter === 'recent' && book.opened);
    return includesQuery && includesFilter && (!tag || book.tags.includes(tag));
  }).sort((a, b) => bookOrders[settings.sort](a, b) || byTitle(a, b) || newest(a, b));
  const groups = groupLibrary(collection, folderSources);
  const matched = new Set(matches);
  const roots = groups.filter(folder => folder.parentId === null);
  const sectionsByRoot = new Map(roots.map(root => [root.id, shelfSections(root, groups)]));
  const matchingFolders = roots.filter(root => sectionsByRoot.get(root.id)
    .some(section => [...section.books].some(book => matched.has(book))));
  shelfFolders = (query || filter !== 'all') && matchingFolders.length ? matchingFolders : roots;
  const previous = groups.find(folder => folder.id === selectedFolder);
  shownFolder = shelfFolders.find(folder => folder.id === (previous?.sourceId ?? selectedFolder)) || shelfFolders[0];
  const sections = sectionsByRoot.get(shownFolder.id);
  const pageBooks = tag ? matches : matches.filter(book => sections.some(section => section.books.has(book)));
  const total = tag ? collection.filter(book => book.tags.includes(tag)).length
    : sections.reduce((sum, section) => sum + section.books.size, 0);
  const count = pageBooks.length === total ? String(total) : `${pageBooks.length} of ${total}`;
  const countLabel = `${count} ${total === 1 ? 'title' : 'titles'}`;
  if ($('library-count').textContent !== countLabel) $('library-count').textContent = countLabel;
  const location = $('library-location');
  const locationLabel = tag || shownFolder.path;
  if (location.textContent !== locationLabel) location.textContent = location.title = locationLabel;
  const locationIcon = $('library-location-icon');
  if (locationIcon.dataset.tag !== String(Boolean(tag))) {
    locationIcon.innerHTML = icon(tag ? 'tag' : 'folder');
    locationIcon.dataset.tag = String(Boolean(tag));
  }
  updateFolderControls();
  $('folder-shelf-nav').hidden = Boolean(tag) || shelfFolders.length < 2;
  const folderIndex = shelfFolders.indexOf(shownFolder);
  $('shelf-previous-folder').disabled = folderIndex <= 0;
  $('shelf-next-folder').disabled = folderIndex >= shelfFolders.length - 1;
  const shelves = $('shelves');
  clearShelfPreview();
  const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
  const available = shelves.clientWidth || Math.min(window.innerWidth * .8, 1120);
  const width = Math.max(0, available - 1.5 * rem);
  const baseWidth = matchMedia('(pointer: coarse), (max-width: 600px)').matches ? 2.05 : 1.65;
  const packing = (subset, name = '') => packShelves(subset, width, settings.scaleSpines, rem, baseWidth)
    .map((entries, index) => ({ entries, name: index === 0 ? name : '' }));
  const packFolders = root => sectionsByRoot.get(root.id).flatMap(section =>
    packing(matches.filter(book => section.books.has(book)), section.name));
  const currentId = tag ? tagShelf : shownFolder.id;
  const current = prepareShelf(currentId, () => tag ? packing(pageBooks) : packFolders(shownFolder));
  for (let row = current.rows.length; row < current.layout.length; row++) {
    current.rows.push(createShelfRow(current.layout[row], current.coverUrls));
  }
  shelves.replaceChildren(...current.rows);
  const keep = [currentId];
  for (const [id, neighbor] of [
    ['shelf-peek-before', !tag && shelfFolders[folderIndex - 1]],
    ['shelf-peek-after', !tag && shelfFolders[folderIndex + 1]],
  ]) {
    const peek = $(id);
    peek.hidden = !neighbor;
    peek.replaceChildren();
    if (!neighbor) continue;
    keep.push(neighbor.id);
    const page = prepareShelf(neighbor.id, () => packFolders(neighbor));
    // Prepare the first screen ahead of the switch. Additional rows are built only
    // when their folder is opened, so a large library doesn't render offscreen.
    for (let row = page.rows.length; row < Math.min(page.layout.length, 4); row++) {
      page.rows.push(createShelfRow(page.layout[row], page.coverUrls));
    }
    const rows = page.rows.slice(0, 4).map(row => {
      const preview = document.createElement('div');
      preview.className = 'shelf';
      const items = [...row.querySelectorAll('.book')];
      const books = id === 'shelf-peek-before' ? items.slice(-2) : items.slice(0, 2);
      for (const book of books) {
        const spine = document.createElement('span');
        spine.className = book.className.replace(/^book\b/, 'book-preview');
        spine.style.cssText = book.style.cssText;
        spine.dataset.binding = book.dataset.binding;
        const pose = book.firstElementChild.cloneNode(true);
        pose.querySelectorAll('.cover,.inspection-back,.inspection-fore,.inspection-top,.inspection-bottom').forEach(element => element.remove());
        spine.append(pose);
        preview.append(spine);
      }
      return preview;
    });
    if (!rows.length) rows.push(Object.assign(document.createElement('div'), { className: 'shelf' }));
    peek.replaceChildren(...rows);
  }
  prunePreparedShelves(keep);
  $('empty').hidden = pageBooks.length > 0;
  const emptyFolder = !tag && !query && filter === 'all' && !total && Boolean(shownFolder.id);
  $('empty').querySelector('h2').textContent = emptyFolder ? 'This folder is empty'
    : books.length ? 'No matching books' : 'The shelf is empty';
  $('first-import').hidden = books.length > 0;
  $('clear-library-filters').hidden = !books.length || emptyFolder;
  $('empty-message').textContent = emptyFolder ? 'Add titles to the folder and scan it again in Manage library.'
    : books.length
    ? 'Try another search or clear your filters.'
    : 'Import a book, comic, or audiobook to start your collection.';
  if (!$('manage').open) $('manage-filter').value = filter;
  for (const button of $('filters').querySelectorAll('[data-filter]')) {
    button.setAttribute('aria-pressed', button.dataset.filter === filter);
  }
  $('filter-tag').setAttribute('aria-pressed', String(Boolean(tag)));
}

function prepareShelf(id, layout) {
  if (!preparedShelves.has(id)) preparedShelves.set(id, { layout: layout(), rows: [], coverUrls: [] });
  return preparedShelves.get(id);
}

function createShelfRow({ entries, name }, coverUrls) {
  const row = document.createElement('div');
  row.className = 'shelf';
  let stack;
  for (const { book, height, cover: coverWidth, width: spineWidth, lean, horizontal } of entries) {
    const button = document.createElement('button');
    button.className = 'book';
    button.dataset.bookId = book.id;
    if (lean) button.classList.add('is-leaning');
    if (horizontal) button.classList.add('is-horizontal');
    const binding = (parseInt(book.id.slice(-2), 16) || 0) % 4;
    button.dataset.binding = String(binding);
    if (!horizontal && spineWidth >= 3.2 && binding % 2 === 0) button.classList.add('title-panel');
    button.setAttribute('aria-label', book.title + ', ' + bookKind(book));
    button.style.setProperty('--book-height', height + 'rem');
    button.style.setProperty('--cover-width', coverWidth + 'rem');
    button.style.setProperty('--spine-width', spineWidth + 'rem');
    const pose = document.createElement('span');
    pose.className = 'book-pose';
    const model = createBookModel(book, cover(book, coverUrls));
    model.style.removeProperty('--depth');
    pose.append(model);
    button.append(pose);
    button.onclick = event => {
      if (!event.detail || button.classList.contains('book-extracted')) {
        showDetails(book);
      } else {
        $('shelves').querySelectorAll('.book-extracted').forEach(book => book.classList.remove('book-extracted'));
        button.style.removeProperty('--grab-turn');
        button.style.removeProperty('--grab-tilt');
        const box = button.getBoundingClientRect();
        const half = model.offsetWidth / 2;
        const center = box.left + box.width / 2;
        const shift = Math.max(8 + half - center, Math.min(0, innerWidth - 8 - half - center));
        button.style.setProperty('--peek-shift', shift + 'px');
        button.classList.add('book-extracted');
      }
    };
    if (horizontal) {
      if (!stack) {
        stack = document.createElement('div');
        stack.className = 'shelf-stack';
        stack.style.setProperty('--stack-width', Math.max(...entries.filter(entry => entry.horizontal).map(entry => entry.height)) + 'rem');
        row.append(stack);
      }
      stack.append(button);
    } else row.append(button);
  }
  if (name) {
    const label = document.createElement('span');
    label.className = 'shelf-directory-label';
    label.textContent = label.title = name;
    row.append(label);
  }
  return row;
}

const tagSymbols = ['tag', 'star', 'book', 'manga', 'audio', 'bookmark', 'folder', 'recent'];
let tagIcons;
try { tagIcons = new Map(JSON.parse(localStorage.tagIcons || '[]')); }
catch { tagIcons = new Map(); }
const chosenTagIcons = new Map();
const tagKey = name => name.trim().toLowerCase();

function tagNames(value) {
  const names = new Map();
  for (const name of value.split(',').map(item => item.trim()).filter(Boolean)) {
    const key = tagKey(name);
    names.set(key, tagIcons.get(key)?.name || books.flatMap(book => book.tags).find(tag => tagKey(tag) === key) || name);
  }
  return [...names.values()];
}

function paintTag(element, name, symbol) {
  element.replaceChildren();
  const picture = document.createElement('span');
  picture.innerHTML = icon(tagSymbols.includes(symbol) ? symbol : 'tag');
  const label = document.createElement('span');
  label.textContent = name;
  element.append(picture, label);
}

function drawDetailTags() {
  const input = $('details-form').elements.tags;
  const target = $('detail-tag-cards');
  target.replaceChildren();
  const existing = new Set(books.flatMap(book => book.tags).map(tagKey));
  for (const name of tagNames(input.value)) {
    const key = tagKey(name);
    const current = tagIcons.get(key)?.symbol || chosenTagIcons.get(key);
    const card = document.createElement('section');
    card.className = 'tag-card';
    const title = document.createElement('div');
    paintTag(title, name, current);
    card.append(title);
    if (!tagIcons.has(key) && !existing.has(key)) {
      const choices = document.createElement('div');
      choices.className = 'tag-symbols';
      choices.setAttribute('role', 'group');
      choices.setAttribute('aria-label', 'Choose an icon for ' + name);
      const instruction = document.createElement('small');
      instruction.textContent = 'Choose an icon';
      card.append(instruction);
      for (const symbol of tagSymbols) {
        const option = document.createElement('button');
        option.type = 'button';
        option.title = symbol;
        option.setAttribute('aria-label', symbol + ' icon for ' + name);
        option.setAttribute('aria-pressed', String(symbol === current));
        option.innerHTML = icon(symbol);
        option.onclick = () => {
          chosenTagIcons.set(key, symbol);
          title.firstElementChild.innerHTML = icon(symbol);
          for (const candidate of choices.children) candidate.setAttribute('aria-pressed', String(candidate === option));
        };
        choices.append(option);
      }
      card.append(choices);
    }
    target.append(card);
  }
}
$('details-form').elements.tags.oninput = event => {
  event.target.setCustomValidity('');
  drawDetailTags();
};

function renderTagFilters(tags) {
  const root = $('filter-tag-cards');
  root.replaceChildren();
  for (const name of tags) {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'tag-card';
    paintTag(button, name, tagIcons.get(tagKey(name))?.symbol);
    button.setAttribute('aria-pressed', String($('tag-filter').value === name));
    button.onclick = () => {
      $('tag-filter').value = $('tag-filter').value === name ? '' : name;
      for (const item of root.children) item.setAttribute('aria-pressed', String(item === button && Boolean($('tag-filter').value)));
    };
    root.append(button);
  }
}

function showDetails(book) {
  detailsBook = book;
  $('edit-details').open = false;
  $('detail-error').hidden = true;
  const form = $('details-form');
  Object.assign(form.elements.title, { value: book.title });
  form.elements.author.value = book.author;
  form.elements.tags.value = book.tags.join(', ');
  form.elements.tags.setCustomValidity('');
  chosenTagIcons.clear();
  drawDetailTags();
  form.elements.spinePages.value = book.spinePages || '';
  form.elements.spinePages.placeholder = book.pageCount ? String(book.pageCount) : 'Automatic';
  form.elements.favorite.checked = book.favorite;
  $('detail-filename').textContent = $('detail-filename').title = book.filename;
  $('detail-kind').textContent = bookKind(book);
  $('detail-kind-icon').innerHTML = icon(bookIcons[book.kind]);
  $('detail-title').textContent = book.title;
  $('detail-author').textContent = book.author;
  $('detail-author').hidden = !book.author;
  $('detail-favorite').hidden = !book.favorite;
  $('book-highlights').hidden = !hasTextSections(book);
  const displayed = hasTextSections(book) ? book.displayPosition : null;
  const page = (displayed?.index ?? book.page ?? 0) + 1;
  const pages = displayed?.count ?? (hasTextSections(book) ? undefined : book.pageCount);
  const audiobook = book.kind === 'audio';
  let position = 'Unopened';
  if (audiobook) {
    position = book.time > 0 ? 'Listening position · ' + clock(book.time) : 'Ready to listen';
  } else if (book.opened) {
    position = pages ? `Page ${page} of ${pages}` : hasTextSections(book) ? 'Saved reading position' : `Page ${page}`;
  } else if (pages) {
    position = `${pages} ${pages === 1 ? 'page' : 'pages'} · Unopened`;
  }
  $('detail-position').textContent = position;
  const progress = $('detail-progress-bar');
  progress.hidden = audiobook || !book.opened || !pages;
  progress.value = progress.hidden ? 0 : Math.min(1, page / pages);
  const marks = Object.keys(book.marks || {}).length;
  $('detail-bookmarks').hidden = !marks;
  $('detail-bookmark-count').textContent = marks + (marks === 1 ? ' bookmark' : ' bookmarks');
  $('detail-use-linked-ebook').hidden = !choosingLinkFor || !['pdf', 'epub', 'text'].includes(book.kind);
  $('detail-link-ebook').hidden = !audiobook || Boolean(choosingLinkFor);
  if (audiobook && !choosingLinkFor) {
    renderLinkedEbookDetails(book);
    $('detail-link-ebook').onclick = () => openLinkEditor(book);
  }
  releaseDetailCover();
  showBookModel($('detail-cover'), book, cover(book));
  $('details').showModal();
}
function releaseDetailCover() {
  const artwork = $('detail-cover').querySelector('img');
  if (artwork) URL.revokeObjectURL(artwork.src);
  $('detail-cover').replaceChildren();
}
$('details').addEventListener('close', () => {
  if (!$('details').open) releaseDetailCover();
});
$('book-highlights').onclick = () => {
  const book = detailsBook;
  bookHighlights.open(book, async () => {
    const entry = await readBookFiles(book);
    if (!entry?.files?.length) throw new Error('Book files are missing.');
    const sections = await loadTextSections(book, entry.files[0]);
    return section => book.edits[section] ?? sections[section]?.text;
  }, match => {
    $('details').close();
    openBook(book, match).catch(report);
  });
};
$('details-form').addEventListener('invalid', () => { $('edit-details').open = true; }, true);
$('details-form').addEventListener('input', () => { $('detail-error').hidden = true; });

function detailError(message) {
  $('detail-error').textContent = message;
  $('detail-error').hidden = false;
}

$('details-form').onsubmit = async event => {
  event.preventDefault();
  const book = detailsBook;
  const form = event.currentTarget.elements;
  const title = form.title.value.trim();
  if (!title) {
    $('edit-details').open = true;
    form.title.focus();
    detailError('Enter a book title.');
    return;
  }
  const tags = tagNames(form.tags.value);
  const existing = new Set(books.flatMap(item => item.tags).map(tagKey));
  const unassigned = tags.find(name => !existing.has(tagKey(name)) && !tagIcons.has(tagKey(name)) && !chosenTagIcons.has(tagKey(name)));
  if (unassigned) {
    $('edit-details').open = true;
    const group = [...$('detail-tag-cards').querySelectorAll('[role=group]')]
      .find(item => item.getAttribute('aria-label') === 'Choose an icon for ' + unassigned);
    group?.querySelector('button')?.focus();
    detailError('Choose an icon for ' + unassigned + '.');
    return;
  }
  try {
    Object.assign(book, { title, author: form.author.value.trim(), favorite: form.favorite.checked,
      tags,
      spinePages: Number(form.spinePages.value) || undefined });
    await saveBook(book);
    for (const name of tags) {
      const key = tagKey(name);
      if (chosenTagIcons.has(key)) tagIcons.set(key, { name, symbol: chosenTagIcons.get(key) });
    }
    localStorage.tagIcons = JSON.stringify([...tagIcons]);
    $('details').close();
    renderLibrary();
    if (event.submitter === $('read-details')) await openBook(book);
  } catch (error) { detailError(error.message || String(error)); }
};

function confirmChange(title, message, action) {
  const dialog = $('confirmation');
  if (dialog.open) return Promise.resolve(false);
  $('confirmation-title').textContent = title;
  $('confirmation-message').textContent = message;
  $('confirmation-accept').textContent = action;
  dialog.returnValue = 'cancel';
  return new Promise(resolve => {
    dialog.addEventListener('close', () => resolve(dialog.returnValue === 'accept'), { once: true });
    dialog.showModal();
  });
}

function confirmTranscriptReplacement() {
  return confirmChange('Replace transcript?', 'This will replace the current transcript and its text edits.', 'Replace transcript');
}

function activityReadingPosition(book) {
  if (book.kind === 'audio') return `Audiobook · ${clock(book.time)}`;
  const page = Math.max(1, (book.page ?? 0) + 1);
  const unit = book.kind === 'text' || book.kind === 'epub' ? 'Section' : 'Page';
  return book.pageCount ? `${unit} ${page} of ${book.pageCount}` : `${unit} ${page}`;
}

async function clearActivityReadingPosition(book) {
  const start = book.kind === 'audio' ? '0:00' : 'the beginning';
  const confirmed = await confirmChange('Clear saved position?',
    `“${book.title}” will start from ${start}. Bookmarks, notes, and edits will stay in the book.`, 'Clear position');
  if (!confirmed || !books.includes(book)) return false;
  if (playback?.book === book) stopPlayback({ savePosition: false });
  if (active?.book === book) closeReader();
  const previous = { page: book.page, time: book.time, pageOffset: book.pageOffset, displayPosition: book.displayPosition };
  Object.assign(book, { page: 0, time: 0 });
  delete book.pageOffset;
  delete book.displayPosition;
  try { await saveBook(book); }
  catch (error) {
    Object.assign(book, previous);
    throw error;
  }
  refreshDock();
  return true;
}

async function hideFromReadingActivity(book) {
  if (!books.includes(book)) return false;
  book.readingHidden = true;
  try { await saveBook(book); }
  catch (error) {
    delete book.readingHidden;
    throw error;
  }
  if (localStorage.lastBook === book.id) delete localStorage.lastBook;
  if (localStorage.lastReading === book.id) delete localStorage.lastReading;
  refreshDock();
  return true;
}

$('delete').onclick = async () => {
  const book = detailsBook;
  if (!await confirmChange('Remove from library?', `“${book.title}” and its reading progress, bookmarks, and edits will be removed.`, 'Remove book')) return;
  try {
    activity.stop(book.id);
    if (playback?.book === book) stopPlayback();
    await removeBook(book.id);
    books = books.filter(item => item !== book);
    $('details').close();
    renderLibrary();
    refreshDock();
  } catch (error) { detailError(error.message || String(error)); }
};
$('search').oninput = () => {
  $('shelf-scroll').scrollTop = 0;
  renderLibrary();
};
$('filters').onclick = event => {
  const button = event.target.closest('[data-filter]');
  if (!button) return;
  filter = button.dataset.filter;
  tag = '';
  $('shelf-scroll').scrollTop = 0;
  renderLibrary();
};
$('filters').onwheel = event => {
  const strip = event.currentTarget;
  if (strip.scrollWidth <= strip.clientWidth || Math.abs(event.deltaX) >= Math.abs(event.deltaY)) return;
  strip.scrollLeft += event.deltaY;
  event.preventDefault();
};
$('filter-tag').onclick = () => {
  $('manage-btn').click();
  $('tag-filter').focus();
};
document.querySelectorAll('[data-close]').forEach(button => button.onclick = () => $(button.dataset.close).close());
document.querySelectorAll('[data-step]').forEach(button => button.onclick = () => {
  const input = $(button.dataset.step);
  if (Number(button.dataset.amount) < 0) input.stepDown();
  else input.stepUp();
});
const settingsForm = $('settings-form');
const enginePicker = settingsForm.elements.engine;
const settingsError = $('settings-error');
function clearSettingsError() {
  settingsError.hidden = true;
  settingsError.textContent = '';
  settingsForm.elements.endpoint.removeAttribute('aria-invalid');
}
settingsForm.addEventListener('input', clearSettingsError);
enginePicker.querySelector('[value="device"]').disabled = !deviceAvailable;
function syncEngineFields() {
  const server = enginePicker.value === 'server';
  $('cpu-setting').hidden = server || !deviceHardware;
  $('size-recommendation').hidden = server || !deviceHardware;
  if (deviceHardware) {
    $('size-recommendation').textContent = `Suggested for this device: ${deviceHardware.recommended} MiB`;
    const backend = settingsForm.elements.whisperBackend;
    backend.options[1].disabled = !deviceHardware.gpu;
    if (backend.value === 'gpu' && !deviceHardware.gpu) backend.value = 'auto';
    $('device-stats').textContent = `${deviceHardware.cores} CPU cores (${deviceHardware.maxThreads} for Whisper) · ${deviceHardware.ramMiB} MiB RAM · ${deviceHardware.freeMiB} MiB free · GPU: ${deviceHardware.gpu || 'No compatible Vulkan device detected'}`;
  }
  $('server-fields').hidden = !server;
  settingsForm.elements.endpoint.disabled = !server;
  settingsForm.elements.token.disabled = !server;
  $('engine-help').textContent = server
    ? 'Transcription sends audio to your configured Whisper server.'
    : 'The bundled Whisper model processes audio on this device.';
}
enginePicker.onchange = syncEngineFields;
function fillForm(form) {
  for (const [name, value] of Object.entries(settings)) {
    const field = form.elements[name];
    if (!field) continue;
    if (typeof value === 'boolean') field.checked = value;
    else field.value = value;
  }
}
function remember(form) {
  for (const [name, value] of Object.entries(defaults)) {
    const field = form.elements[name];
    if (!field || field.disabled) continue;
    settings[name] = typeof value === 'boolean' ? field.checked
      : typeof value === 'number' ? Number(field.value) : field.value.trim();
  }
  localStorage.settings = JSON.stringify(settings);
}
$('settings-btn').onclick = () => {
  clearSettingsError();
  fillForm(settingsForm);
  if (!deviceAvailable) enginePicker.value = 'server';
  syncEngineFields();
  for (const tile of settingsForm.querySelectorAll('[data-format]')) {
    tile.setAttribute('aria-pressed', settings.formats.includes(tile.dataset.format));
  }
  $('settings').showModal();
};
settingsForm.querySelectorAll('[data-format]').forEach(tile => tile.onclick = () => {
  tile.setAttribute('aria-pressed', tile.getAttribute('aria-pressed') !== 'true');
});
settingsForm.onsubmit = event => {
  event.preventDefault();
  const fields = settingsForm.elements;
  try {
    if (fields.engine.value === 'server') {
      if (fields.endpoint.value) validateEndpoint(fields.endpoint.value);
      if (fields.auto.checked && !fields.endpoint.value) throw new Error('Enter a transcription server URL first.');
    }
    settings.formats = [...settingsForm.querySelectorAll('[data-format][aria-pressed="true"]')]
      .map(tile => tile.dataset.format);
    remember(settingsForm);
    theme();
    renderLibrary();
    $('settings').close();
    notice();
  } catch (error) {
    settingsError.textContent = error.message;
    settingsError.hidden = false;
    fields.endpoint.setAttribute('aria-invalid', 'true');
    fields.endpoint.focus();
    settingsError.scrollIntoView({ block: 'center' });
  }
};
$('manage-btn').onclick = () => {
  $('copy-folder-books').checked = Boolean(settings.copyFolderBooks);
  $('copy-folder-books').closest('label').hidden = !native;
  renderLibrary();
  fillForm($('manage-form'));
  renderFolderSources();
  $('manage').showModal();
};
$('manage-form').onsubmit = event => {
  event.preventDefault();
  remember(event.currentTarget);
  filter = $('manage-filter').value;
  tag = $('tag-filter').value;
  $('shelf-scroll').scrollTop = 0;
  renderLibrary();
  $('manage').close();
};
function chooseFiles() {
  if (importBusy || scanningFolder) return;
  $('manage').close();
  $('files').click();
}
$('import').onclick = $('first-import').onclick = chooseFiles;
$('clear-library-filters').onclick = () => {
  $('search').value = '';
  filter = 'all';
  tag = '';
  renderLibrary();
  $('search').focus();
};
const sortDialog = $('library-sort');
$('sort-open').onclick = () => {
  for (const button of sortDialog.querySelectorAll('[data-sort]')) {
    button.setAttribute('aria-pressed', String(button.dataset.sort === settings.sort));
  }
  sortDialog.showModal();
  sortDialog.querySelector('[aria-pressed="true"]').focus();
};
sortDialog.querySelectorAll('[data-sort]').forEach(button => button.onclick = () => {
  settings.sort = button.dataset.sort;
  localStorage.settings = JSON.stringify(settings);
  sortDialog.close();
  $('shelf-scroll').scrollTop = 0;
  renderLibrary();
});
function folderOnShelf() {
  return tag ? undefined : folderSources.find(source => source.id === shownFolder?.sourceId);
}

function updateFolderControls() {
  const source = folderOnShelf();
  const refresh = $('refresh-folder');
  const openFolder = $('open-shelf-folder');
  refresh.disabled = openFolder.disabled = !source || importBusy || scanningFolder;
  refresh.title = source ? 'Check for new books in ' + source.path : 'Refresh folder';
  openFolder.title = source ? 'Open folder ' + source.path : $('library-location').textContent;
}

function pickFolder(source, expected) {
  if (importBusy || scanningFolder) return;
  const androidFolders = window.AndroidFolders;
  if (androidFolders) {
    if (source?.tree && androidFolders.pickFrom) androidFolders.pickFrom(source.tree);
    else androidFolders.pick();
  } else {
    browserRefreshSource = expected;
    $('folder-files').click();
  }
}

function refreshFolder(source) {
  if (!source || importBusy || scanningFolder) return;
  if (source.tree) scanFolder(source);
  else pickFolder(source, source);
}

$('refresh-folder').onclick = () => refreshFolder(folderOnShelf());
$('open-shelf-folder').onclick = () => {
  const source = folderOnShelf();
  if (source) pickFolder(source);
};

function renderFolderSources() {
  const target = $('folder-sources');
  target.replaceChildren();
  for (const source of folderSources) {
    const wrapper = document.createElement('div');
    wrapper.className = 'folder-source';
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'tile';
    const folderName = source.path.split(/[\\/]/).filter(Boolean).at(-1) || source.path;
    button.setAttribute('aria-label', 'Import again from ' + folderName);
    button.title = folderName;
    button.innerHTML = icon('folder');
    const name = document.createElement('span');
    name.textContent = folderName;
    button.append(name);
    button.disabled = importBusy || scanningFolder;
    button.onclick = () => {
      settings.copyFolderBooks = $('copy-folder-books').checked;
      localStorage.settings = JSON.stringify(settings);
      $('manage').close();
      chooseShelfFolder(source.id);
      renderLibrary();
      refreshFolder(source);
    };
    wrapper.append(button);
    target.append(wrapper);
  }
}
function rememberFolder(source) {
  if (folderSources.some(existing => existing.id === source.id)) return;
  folderSources.push(source);
  localStorage.folderSources = JSON.stringify(folderSources);
}
$('import-folder').onclick = () => {
  if (importBusy || scanningFolder) return;
  settings.copyFolderBooks = $('copy-folder-books').checked;
  localStorage.settings = JSON.stringify(settings);
  $('manage').close();
  pickFolder();
};
function readFolderSelection() {
  const result = window.AndroidFolders?.takePickerResult?.();
  if (!result) return false;
  const [tree, path, error] = JSON.parse(result);
  if (error) report(error);
  if (!tree) return false;
  chooseShelfFolder(tree);
  scanFolder({ tree, id: tree, path });
  return true;
}

const readBookFiles = (book, signal) => book.folderFile ? openFolderBook(book, signal) : openFiles(book.id);
const coverQueue = new Set();
let generatingCovers = false;
async function smallCover(blob) {
  const image = await createImageBitmap(blob);
  try {
    const scale = Math.min(1, 420 / Math.max(image.width, image.height));
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(image.width * scale));
    canvas.height = Math.max(1, Math.round(image.height * scale));
    canvas.getContext('2d').drawImage(image, 0, 0, canvas.width, canvas.height);
    return await new Promise(resolve => canvas.toBlob(resolve, 'image/webp', .82));
  } finally { image.close(); }
}
function queueFolderCover(book) {
  if (book.folderFile && ['manga', 'epub'].includes(book.kind) &&
    ((!book.cover && !book.coverChecked) || book.cover?.size > 256 * 1024)) coverQueue.add(book);
  if (generatingCovers || !coverQueue.size) return;
  generatingCovers = true;
  const next = async () => {
    if (importBusy || scanningFolder || active) {
      setTimeout(next, 800);
      return;
    }
    const candidate = coverQueue.values().next().value;
    if (!candidate) { generatingCovers = false; return; }
    coverQueue.delete(candidate);
    try {
      if (books.includes(candidate)) {
        const entry = candidate.cover ? undefined : await readBookFiles(candidate);
        const first = entry?.sources?.[0];
        let image = candidate.cover || (first ? await first.loadImage() : undefined);
        if (!image && candidate.kind === 'epub' && entry?.files?.[0]) {
          image = await epubCover(entry.files[0]);
        }
        if (image && image.size < 24 * 1024 * 1024) candidate.cover = await smallCover(image) || candidate.cover;
        if (entry?.sources?.length) candidate.pageCount = entry.sources.length;
        candidate.coverChecked = true;
        await saveBook(candidate);
        if (!active && !document.querySelector('dialog[open]') && !$('shelves').querySelector('.peek,.book-extracted')) {
          renderLibrary();
        } else if (candidate.cover) {
          const current = preparedShelves.get(tag ? tagShelf : shownFolder?.id);
          const shelfBook = $('shelves').querySelector(`[data-book-id="${CSS.escape(candidate.id)}"]`);
          const updateFaces = (root, urls) => {
            const front = root?.querySelector('.inspection-front .cover');
            const back = root?.querySelector('.inspection-back .cover');
            if (!front || !back) return;
            const art = cover(candidate, urls);
            front.replaceWith(art);
            back.replaceWith(art.cloneNode(true));
          };
          if (current) updateFaces(shelfBook, current.coverUrls);
          if ($('details').open && detailsBook === candidate) updateFaces($('detail-cover'));
        }
      }
    } catch { /* A missing folder file can be retried on rescan. */ }
    if (coverQueue.size) setTimeout(next, 120);
    else generatingCovers = false;
  };
  setTimeout(next, 120);
}

async function scanFolder(source) {
  if (importBusy || scanningFolder) return;
  scanningFolder = true;
  updateFolderControls();
  const signal = activity.start('folder', source.path, 'Scanning folder');
  let failed = false;
  window.AndroidLibraryWork?.keepRunning("folder", true);
  localStorage.pendingFolder = JSON.stringify(source);
  notice('Scanning ' + source.path + '…');
  try {
    const query = new URLSearchParams({ tree: source.tree });
    const response = await fetch('/folder-import/index?' + query, { signal });
    const entries = await response.json();
    if (!response.ok) throw new Error(entries.error || 'Could not scan this folder.');
    rememberFolder(source);
    await importFiles(entries.map(entry => ({
      ...entry,
      load: () => folderFile(entry, signal),
    })), source, signal);
  } catch (error) {
    failed = true;
    if (!signal.aborted) report(error);
  }
  finally {
    await fetch('/folder-import/finish').catch(() => {});
    scanningFolder = false;
    updateFolderControls();
    if ($('manage').open) renderFolderSources();
    activity.finish('folder', signal.aborted ? 'Stopped' : failed ? 'Scan failed' : 'Scan finished');
    delete localStorage.pendingFolder;
    window.AndroidLibraryWork?.keepRunning("folder", false);
  }
}

$('folder-files').addEventListener('cancel', () => { browserRefreshSource = undefined; });
$('files').onchange = $('folder-files').onchange = async event => {
  const files = [...event.target.files];
  const folder = event.target.id === 'folder-files';
  const expected = folder && browserRefreshSource;
  if (folder) browserRefreshSource = undefined;
  event.target.value = '';
  if (importBusy || scanningFolder || !files.length) return;
  const root = folder ? files[0].webkitRelativePath.split('/')[0] : '';
  const source = root ? { path: root, id: 'browser:' + root } : null;
  if (expected && source?.id !== expected.id) {
    notice('Choose ' + expected.path + ' to refresh that folder.', true, 3500);
    return;
  }
  try {
    chooseShelfFolder(source?.id ?? '');
    if (source) rememberFolder(source);
    await importFiles(files.map(file => ({
      name: file.name, size: file.size, type: file.type,
      path: source ? file.webkitRelativePath.split('/').slice(1).join('/') : file.name,
      // Comic archives are read in slices and only their extracted pages are stored.
      load: () => native && kindOf(file.name, file.type) !== 'archive' ? new Response(file.stream(), {
        headers: { 'Content-Type': file.type || 'application/octet-stream' },
      }).blob() : file,
    })), source);
  } catch (error) { report(error); }
};

async function importFiles(files, folder, signal = activity.start('files', 'File import', 'Preparing')) {
  const operation = folder?.tree ? 'folder' : 'files';
  importBusy = true;
  updateFolderControls();
  $('first-import').disabled = $('import').disabled = $('import-folder').disabled = true;
  notice('Importing files…');
  let added = 0;
  let copied = 0;
  let failed = false;
  const failures = [];
  const sourceKeys = new Set(books.map(book => book.sourceKey).filter(Boolean));
  const keyFor = (path, index) => folder ? JSON.stringify([folder.id, path, index]) : undefined;
  const pendingIndex = [];
  function publish(book) {
    books.push(book);
    if (book.sourceKey) sourceKeys.add(book.sourceKey);
    if (book.folderFile) queueFolderCover(book);
    else measureBook(book);
    added++;
    activity.update(operation, added + (added === 1 ? ' book imported' : ' books imported'));
    showImportedBooks();
    if (book.kind === 'audio' && settings.auto && !book.folderFile) enqueue(book);
  }
  async function flushIndex() {
    if (!pendingIndex.length) return;
    signal.throwIfAborted();
    const batch = pendingIndex.splice(0);
    await addFolderBooks(batch);
    batch.forEach(publish);
  }
  async function store(item, sourceKey) {
    signal.throwIfAborted();
    if (sourceKeys.has(sourceKey)) return;
    const book = { id: crypto.randomUUID(), author: '', tags: [], favorite: false, created: Date.now(),
      page: 0, time: 0, marks: {}, edits: {}, ink: {}, color: colors[(books.length + pendingIndex.length) % colors.length],
      kind: item.kind, filename: item.filename, title: item.title, sourceKey, sourceId: folder?.id, imageOnly: item.imageOnly, folderFile: item.folderFile };
    if (item.folderFile) {
      pendingIndex.push(book);
      if (pendingIndex.length >= 24) await flushIndex();
      return;
    }
    else if (item.images) await addComic(book, item.images, signal);
    else {
      if (item.kind === 'manga' && item.files[0].size < 24 * 1024 * 1024) book.cover = item.files[0];
      await addBook(book, item.files);
    }
    publish(book);
  }
  try {
    const imageGroups = new Map();
    const bookPaths = new Set();
    const companionImport = !folder && files.some(file => isDocumentFile(file.name, file.type));
    for (const file of files) {
      signal.throwIfAborted();
      const kind = kindOf(file.name, file.type);
      if (companionImport && kind === 'manga' && isCoverFile(file.name)) continue;
      const dir = folder ? parentPath(file.path) : '';
      if (folder && isDocumentFile(file.name, file.type)) bookPaths.add(dir);
      if (folder && kind === 'manga' && isCoverFile(file.name)) {
        if (!imageGroups.has(dir)) imageGroups.set(dir, []);
        imageGroups.get(dir).push(file);
        continue;
      }
      if (!settings.formats.includes(kind)) {
        if (!folder || isDocumentFile(file.name, file.type)) failures.push(file.path + ' (unsupported or disabled format)');
        continue;
      }
      if (folder && kind === 'manga') {
        if (!imageGroups.has(dir)) imageGroups.set(dir, []);
        imageGroups.get(dir).push(file);
        continue;
      }
      try {
        const indexedComic = kind === 'archive' && ['cbz', 'cbr'].includes(extension(file.name));
        if (folder?.tree && file.documentId && file.size !== 0 && ['pdf', 'epub', 'text', 'audio', 'archive'].includes(kind)
          && !settings.copyFolderBooks && (kind !== 'archive' || (indexedComic && file.size > 0 && settings.formats.includes('manga')))) {
          const key = keyFor(file.path, []);
          const existing = books.find(book => book.sourceKey === key);
          const reference = { tree: folder.tree, documentId: file.documentId, size: file.size, type: file.type };
          if (existing?.folderFile && JSON.stringify(existing.folderFile) !== JSON.stringify(reference)) {
            existing.folderFile = reference;
            delete existing.coverChecked;
            delete existing.cover;
            delete existing.pageCount;
            await saveBook(existing);
            queueFolderCover(existing);
          } else if (!existing) {
            await store({ kind: indexedComic ? 'manga' : kind, title: file.name.replace(/\.[^.]+$/, ''),
              filename: file.name, folderFile: reference, imageOnly: false }, key);
          }
          continue;
        }
        if (sourceKeys.has(keyFor(file.path, [])) && (kind !== 'archive' || indexedComic)) {
          const existing = books.find(book => book.sourceKey === keyFor(file.path, []));
          if (existing?.folderFile && settings.copyFolderBooks) {
            const entry = await readBookFiles(existing, signal);
            if (entry.sources) {
              await addComic(existing, (async function* () {
                for (const [index, page] of entry.sources.entries()) {
                  yield { name: String(index), blob: await page.loadImage() };
                }
              })(), signal, true);
            } else await copyFolderBook(existing, await Promise.all(entry.files.map(file => file.copy ? file.copy() : file)));
            copied++;
            activity.update(operation, `${copied} copied into library`);
          }
          continue;
        }
        const blob = await file.load();
        if (!blob.size || (file.size >= 0 && blob.size !== file.size)) throw new Error('Could not copy the complete file');
        let count = 0;
        const skipped = (member, reason) => failures.push(`${[file.path, ...member].join(' / ')} (${reason})`);
        for await (const item of importItems(file.name, blob, { maxDepth: settings.depth, mime: file.type, signal, skipped })) {
          const key = keyFor(file.path, item.archivePath);
          count++;
          if (!settings.formats.includes(item.kind)) {
            skipped(item.archivePath, 'disabled format');
            continue;
          }
          try {
            if (native && item.files?.[0] === blob) {
              if (blob.copy) item.files[0] = await blob.copy();
              else if (blob instanceof File) {
                item.files[0] = await new Response(blob.stream(), { headers: { 'Content-Type': blob.type } }).blob();
              }
            }
            await store(item, key);
          }
          catch (error) {
            signal.throwIfAborted();
            skipped(item.archivePath, error.message);
          }
        }
        if (!count) failures.push(file.name + ' (no supported content)');
      } catch (error) { failures.push(file.name + ' (' + error.message + ')'); }
    }
    await flushIndex();
    const editions = importedEbookDirectories();
    for (const [dir, images] of imageGroups) {
      const epub = editions.get(sourceDirectory(folder.id, dir));
      const coverFile = images.find(file => /^cover\.(?:jpe?g|png|webp)$/i.test(file.name))
        || images.find(file => isCoverFile(file.name));
      if (epub && !epub.cover && coverFile && coverFile.size <= 24 * 1024 * 1024) {
        try {
          signal.throwIfAborted();
          const image = await coverFile.load();
          if (image.size && image.size <= 24 * 1024 * 1024 && (coverFile.size < 0 || image.size === coverFile.size)) {
            const cover = imageBlob(coverFile.name, image);
            epub.cover = epub.folderFile ? await smallCover(cover) : cover;
            await persist(epub);
          }
        } catch (error) {
          signal.throwIfAborted();
          failures.push(coverFile.name + ' (' + error.message + ')');
        }
      }
      if (!settings.formats.includes('manga') || images.every(image => isCoverFile(image.name))
        || (images.length === 1 && bookPaths.has(dir))) continue;
      const key = keyFor(dir, 'images');
      const existing = books.find(book => book.sourceKey === key);
      if (existing && !(existing.folderFile?.images && settings.copyFolderBooks)) continue;
      images.sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));
      const title = dir.split('/').pop() || folder.path.split(/[/\\]/).pop();
      if (folder.tree && !settings.copyFolderBooks && images.every(file => file.documentId && file.size !== 0)) {
        const references = images.map(file => ({ documentId: file.documentId, name: file.name, size: file.size, type: file.type }));
        await store({ kind: 'manga', filename: title, title, imageOnly: images.length === 1,
          folderFile: { tree: folder.tree, images: references } }, key);
        continue;
      }
      const pages = [];
      for (const file of images) {
        signal.throwIfAborted();
        try {
          const blob = await file.load();
          if (!blob.size || (file.size >= 0 && blob.size !== file.size)) throw new Error('Could not copy the complete file');
          pages.push(imageBlob(file.name, blob));
        } catch (error) { failures.push(file.name + ' (' + error.message + ')'); }
      }
      if (pages.length === images.length) {
        try {
          if (existing) { await copyFolderBook(existing, pages); copied++; }
          else await store({ kind: 'manga', filename: title, title, files: pages, imageOnly: pages.length === 1 }, key);
        }
        catch (error) {
          signal.throwIfAborted();
          failures.push(title + ' (' + error.message + ')');
        }
      }
    }
    await flushIndex();
    renderLibrary();
    refreshMeasuredShelf();
    const result = copied ? `Copied ${copied} ${copied === 1 ? 'book' : 'books'} into the library.${added ? ` Imported ${added} new.` : ''}`
      : !added && folder && !failures.length ? 'No new books found.' : `Imported ${added} ${added === 1 ? 'book' : 'books'}.`;
    notice(result + (failures.length ? ' Skipped ' + failures.join(', ') : ''),
      failures.length > 0, failures.length ? 0 : 3500);
  } catch (error) {
    if (signal.aborted) {
      renderLibrary();
      notice('Import stopped. ' + added + ' books added.', false, 3500);
    } else { failed = true; report(error); }
  }
  finally {
    if (operation === 'files') activity.finish(operation, signal.aborted ? 'Stopped' : failed ? 'Import failed' : `${added} imported`);
    importBusy = false;
    updateFolderControls();
    $('first-import').disabled = $('import').disabled = $('import-folder').disabled = false;
    renderFolderSources();
  }
}

function closeReader(restoreSystemBars = true) {
  generation++;
  notice();
  pageCleanup();
  pageCleanup = () => {};
  active?.topObserver?.disconnect();
  active?.cancelPendingPage?.();
  active?.dispose?.();
  active = undefined;
  const reader = $('reader');
  reader.replaceChildren();
  reader.hidden = true;
  delete reader.dataset.immersive;
  delete reader.dataset.controls;
  if (restoreSystemBars) window.AndroidLibraryWork?.setImmersive?.(false);
  $('library').hidden = false;
  renderLibrary();
  refreshDock();
}
function toggleReadingChrome(state, show = !state.chromeOpen) {
  if (active !== state || !state.immersive) return;
  const top = $('reader-top-overlay');
  const footer = $('reader').querySelector('.reader-tools');
  const body = $('reader-body');
  if (!show && state.tool !== 'read') $('stop-drawing')?.click();
  if (!show && $('appearance-toggle')?.getAttribute('aria-expanded') === 'true') $('appearance-toggle').click();
  state.chromeOpen = show;
  if (!show && (top.contains(document.activeElement) || footer?.contains(document.activeElement))) {
    body.focus({ preventScroll: true });
  }
  $('reader').toggleAttribute('data-controls', show);
  $('reading-tools-toggle')?.setAttribute('aria-expanded', String(show));
  top.inert = false;
  if (footer) footer.inert = !show;
  body.setAttribute('aria-description', show
    ? 'Tap the middle of the page or press Enter to hide reading controls.'
    : 'Tap the middle of the page or press Enter to show reading controls.');
}
window.readerBack = () => {
  const dialog = document.querySelector('#confirmation[open]')
    || document.activeElement?.closest('dialog[open]') || [...document.querySelectorAll('dialog[open]')].at(-1);
  if (dialog) { dialog.close(); return true; }
  if (choosingLinkFor) { endLinkBrowsing(); return true; }
  if (active && $('appearance-toggle')?.getAttribute('aria-expanded') === 'true') {
    $('appearance-toggle').click();
    return true;
  }
  if (active?.chromeOpen) { toggleReadingChrome(active, false); return true; }
  if (active) { closeReader(); return true; }
  return false;
};

function validateEndpoint(value) {
  const endpoint = new URL(value);
  const loopback = endpoint.protocol === 'http:' && ['localhost', '127.0.0.1', '[::1]'].includes(endpoint.hostname)
    && location.hostname !== 'alessandria.local';
  if (endpoint.protocol !== 'https:' && !loopback) throw new Error('Enter an HTTPS transcription URL.');
  if (endpoint.username || endpoint.password) throw new Error('Use the access token field for credentials.');
  return endpoint;
}

function normalizeTranscript(data) {
  const source = data.paragraphs?.flatMap(paragraph => paragraph.phrases || []) || data.segments;
  if (!Array.isArray(source)) throw new Error('Expected timestamped segments or MVP alignment JSON.');
  const segments = source.map(segment => {
    const words = (segment.words || []).map(word => ({
      start: Number(word.start), end: Number(word.end), text: String(word.text ?? word.word ?? '').trim(),
    })).filter(word => Number.isFinite(word.start) && word.start >= 0 && word.end > word.start && word.text)
      .sort((a, b) => a.start - b.start);
    return { start: Number(segment.start ?? words[0]?.start), end: Number(segment.end ?? words.at(-1)?.end),
      text: String(segment.text ?? words.map(word => word.text).join(' ')).trim(), words };
  }).filter(segment => Number.isFinite(segment.start) && Number.isFinite(segment.end)
    && segment.start >= 0 && segment.end > segment.start && segment.text);
  return segments.sort((a, b) => a.start - b.start);
}

const alignmentJobs = new Map();
let linkingBook;
let linkChoice;
let choosingLinkFor;
const linkedEbook = book => books.find(ebook => ebook.id === book.ebookLink?.bookId);
const hasSampling = () => Boolean(window.AndroidWhisper?.startSampled);

function renderLinkedEbookDetails(book) {
  $('detail-linked-ebook').textContent = linkedEbook(book)?.title || 'Choose a book from your library';
}

function updateLinkEditor() {
  const book = linkingBook;
  const matching = alignmentJobs.has(book.id);
  $('link-selected-book').textContent = linkChoice ? linkChoice.title : 'Choose an ebook from the library';
  $('link-remove-book').hidden = !linkChoice;
  $('link-ebook-match').disabled = !linkChoice || matching || !(book.transcript?.length || hasSampling());
  $('linked-transcribe').disabled = matching || jobs.has(book.id);
  $('link-ebook-quick').hidden = !window.AndroidWhisper?.startWindow || Boolean(book.transcript?.length);
  $('link-ebook-quick').disabled = !linkChoice || matching || jobs.has(book.id);
  $('linked-transcribe').textContent = book.transcript?.length ? 'Transcribe audiobook again' : 'Transcribe audiobook';
  $('link-ebook-match').textContent = linkChoice && book.ebookLink?.bookId === linkChoice.id && book.ebookLink.sampleWindows?.length && !book.transcript?.length
    ? 'Retry sampled matching' : 'Match timing';
  let hint = '';
  if (matching) hint = 'Matching timing. You can follow progress or stop it in Jobs.';
  else if (book.ebookLink?.bookId === linkChoice?.id && book.ebookLink?.passages?.length) {
    hint = `${book.ebookLink.matches} matched passages · ${book.ebookLink.score}% phrase match score.`;
  } else if (linkChoice && book.transcript?.length) hint = 'Match timing against the saved transcript.';
  else if (linkChoice && hasSampling()) hint = 'Whisper will sample the audiobook and refine the match where needed.';
  else if (linkChoice) hint = 'Import timing JSON or transcribe first to match timing here.';
  $('link-ebook-info').textContent = hint;
}

function openLinkEditor(book) {
  linkingBook = book;
  linkChoice = linkedEbook(book);
  $('link-ebook-feedback').textContent = '';
  updateLinkEditor();
  $('link-ebook').showModal();
}

$('link-browse-library').onclick = () => {
  choosingLinkFor = linkingBook;
  $('link-ebook').close();
  if ($('details').open) $('details').close();
  if (active) closeReader();
  $('library-link-mode').hidden = false;
  $('library-link-label').textContent = 'Choose an ebook for ' + choosingLinkFor.title;
  $('search').value = '';
  filter = 'all';
  tag = '';
  renderLibrary();
};

function endLinkBrowsing() {
  const book = choosingLinkFor;
  choosingLinkFor = undefined;
  $('library-link-mode').hidden = true;
  if (book && books.includes(book)) openLinkEditor(book);
}

$('library-link-cancel').onclick = endLinkBrowsing;
$('link-remove-book').onclick = () => { linkChoice = undefined; updateLinkEditor(); };

async function saveEbookLink(book, ebook) {
  const previous = book.ebookLink;
  if (previous?.bookId === ebook?.id) return false;
  activity.stop(alignmentJobs.get(book.id));
  book.ebookLink = ebook ? { bookId: ebook.id } : undefined;
  try { await saveBook(book); }
  catch (error) { book.ebookLink = previous; throw error; }
  if ($('details').open && detailsBook === book) renderLinkedEbookDetails(book);
  if (active?.book === book && active.audio) {
    active.followLinked = false;
    renderTranscript(active);
  }
  return true;
}

$('detail-use-linked-ebook').onclick = async () => {
  const audio = choosingLinkFor;
  const ebook = detailsBook;
  if (!audio || !books.includes(audio) || !books.includes(ebook)) return;
  try {
    await saveEbookLink(audio, ebook);
    $('details').close();
    endLinkBrowsing();
  } catch (error) { detailError(error.message); }
};

$('link-ebook-form').onsubmit = async event => {
  event.preventDefault();
  const book = linkingBook;
  const ebook = linkChoice;
  if (ebook && !books.includes(ebook)) {
    $('link-ebook-feedback').textContent = 'This ebook is no longer in the library.';
    return;
  }
  try {
    const changed = await saveEbookLink(book, ebook);
    if (ebook && [ $('link-ebook-match'), $('link-ebook-quick') ].includes(event.submitter)) {
      queueEbookAlignment(book, ebook, event.submitter === $('link-ebook-quick'));
      updateLinkEditor();
    } else if (linkingBook === book) {
      $('link-ebook').close();
      if (changed && (active?.book === book || active?.linkedAudio === book)) await openBook(book);
    }
  } catch (error) { $('link-ebook-feedback').textContent = error.message; }
};

async function readPdfSections(pdf, signal) {
  const texts = [];
  for (let page = 1; page <= pdf.numPages; page++) {
    signal?.throwIfAborted();
    const content = await (await pdf.getPage(page)).getTextContent();
    texts.push(content.items.map(item => item.str || '').join(' '));
  }
  return texts;
}

async function addPdfWordLayer(surface, page, index, viewport, canvas, signal) {
  const { TextLayer } = await loadPdf();
  const content = await page.getTextContent();
  if (signal.aborted || !content.items.length) return;
  const overlay = document.createElement('div');
  overlay.className = 'pdf-word-layer';
  overlay.dataset.pdfPage = index;
  overlay.style.setProperty('--scale-factor', viewport.scale);
  surface.append(overlay);
  const layer = new TextLayer({ textContentSource: content, container: overlay, viewport });
  signal.addEventListener('abort', () => layer.cancel(), { once: true });
  await layer.render();
  let offset = 0;
  layer.textDivs.forEach((element, index) => {
    element.dataset.textOffset = offset;
    offset += (content.items[index]?.str?.length ?? 0) + 1;
  });
  const resize = new ResizeObserver(() => {
    overlay.style.width = viewport.width + 'px';
    overlay.style.height = viewport.height + 'px';
    overlay.style.transform = 'scale(' + canvas.clientWidth / viewport.width + ')';
  });
  resize.observe(canvas);
  signal.addEventListener('abort', () => resize.disconnect(), { once: true });
}

async function ebookText(book, signal) {
  const blob = (await readBookFiles(book, signal))?.files?.[0];
  if (!blob) throw new Error('The ebook file is missing.');
  if (book.kind === 'pdf') {
    const pdf = await loadPdf();
    const task = pdf.getDocument({ data: new Uint8Array(await blob.arrayBuffer()), isEvalSupported: false });
    try {
      const document = await task.promise;
      return (await readPdfSections(document, signal)).join('\n\n');
    } finally { await task.destroy(); }
  }
  const pages = book.kind === 'epub' ? await epubPages(blob) : await plainPages(book.filename, blob);
  return pages.map((page, index) => book.edits[index] ?? page.text ?? '').join('\n\n');
}

async function audiobookDuration(book, blob, signal) {
  signal.throwIfAborted();
  if (playback?.book === book && Number.isFinite(audioElement.duration) && audioElement.duration > 0) return audioElement.duration;
  const url = book.folderFile ? audioSource(book) : URL.createObjectURL(blob);
  const probe = new Audio();
  try {
    return await new Promise((resolve, reject) => {
      const finish = result => { clearTimeout(timer); signal.removeEventListener('abort', abort); resolve(result); };
      const abort = () => { clearTimeout(timer); reject(signal.reason); };
      const timer = setTimeout(() => finish(undefined), 5000);
      signal.addEventListener('abort', abort, { once: true });
      probe.onloadedmetadata = () => finish(Number.isFinite(probe.duration) && probe.duration > 0 ? probe.duration : undefined);
      probe.onerror = () => finish(undefined);
      probe.preload = 'metadata';
      probe.src = url;
    });
  } finally {
    probe.removeAttribute('src');
    probe.load();
    if (url.startsWith('blob:')) URL.revokeObjectURL(url);
  }
}

async function sampleAudiobookAdaptively(book, text, id, signal, language, backend, maximum, quick) {
  const blob = book.folderFile ? undefined : (await openFiles(book.id))?.files?.[0];
  if (!book.folderFile && !blob?.size) throw new Error('The audiobook file is empty or missing.');
  if (blob?.size > maximum) throw new Error('The copied audio exceeds the configured transcription size limit.');
  const duration = await audiobookDuration(book, blob, signal);
  if (!duration || !window.AndroidWhisper?.startWindow) {
    if (quick) throw new Error('Quick alignment needs the audiobook duration and Android window sampling.');
    const source = blob || (await readBookFiles(book, signal))?.files?.[0];
    if (!source?.size || source.size > maximum) throw new Error('Could not sample this audiobook.');
    const result = await transcribeOnDevice(id, source, language, backend,
      (percent, _, device) => activity.update(id, `Sampling audio · ${device || 'On device'} · ${percent}%`, percent), signal, true);
    return { transcript: normalizeTranscript(result), duration: result.duration, windows: [] };
  }
  let prior = book.ebookLink?.sampleWindows ?? [];
  let planner = adaptiveSampling(duration, prior, 0, quick);
  if (!quick && prior.length && !planner.next()) {
    planner = adaptiveSampling(duration, prior, planner.coverage() + Math.min(duration * .025, 900));
    if (!planner.next()) {
      prior = [];
      planner = adaptiveSampling(duration);
    }
  }
  const transcript = [...(prior.length ? book.ebookLink.sampledTranscript ?? [] : [])];
  const align = createTimedWordAligner(text);
  // A separate cache key keeps the browser reader from discarding a running sampling job.
  const cacheKey = crypto.randomUUID();
  const budgetMs = 19 * 60 * 1000;
  const startedAt = performance.now();
  const budget = new AbortController();
  const timer = quick ? setTimeout(() => budget.abort(), budgetMs) : undefined;
  const probeSignal = quick ? AbortSignal.any([signal, budget.signal]) : signal;
  try {
    for (let sample = planner.next(); sample; sample = planner.next()) {
      signal.throwIfAborted();
      if (budget.signal.aborted) break;
      const center = (sample.start + sample.end) / 2;
      const seconds = Math.max(24, Math.min(90, Math.ceil(sample.end - sample.start)));
      const probeId = crypto.randomUUID();
      const covered = planner.coverage();
      try {
        const result = await transcribeOnDevice(probeId, blob, language, backend, (percent, _, device) => {
          const fraction = quick ? (performance.now() - startedAt) / budgetMs
            : (covered + seconds * percent / 100) / planner.minimum;
          const progress = Math.min(99, Math.round(100 * fraction));
          activity.update(id, `Sampling ${clock(center)} · ${device || 'On device'} · ${Math.round(100 * covered / duration)}% of audio`, progress);
        }, probeSignal, false, { center, seconds, document: book.folderFile, bookId: book.folderFile ? undefined : cacheKey });
        const segments = normalizeTranscript(result).filter(segment => (segment.start + segment.end) / 2 >= sample.start
          && (segment.start + segment.end) / 2 < sample.end);
        const previous = sample.previous?.score >= .55 ? sample.previous : undefined;
        const following = sample.following?.score >= .55 ? sample.following : undefined;
        const assessment = assessAudioSample(align, segments, previous, following);
        planner.record({ start: sample.start, end: sample.end, ...assessment });
        transcript.push(...segments);
        signal.throwIfAborted();
        if (!books.includes(book) || !book.ebookLink) throw new Error('This audiobook is no longer linked.');
        book.ebookLink = { ...book.ebookLink, sampledTranscript: [...transcript].sort((a, b) => a.start - b.start),
          sampleWindows: [...planner.windows] };
        await saveBook(book);
      } catch (error) {
        if (!budget.signal.aborted || signal.aborted) throw error;
        break;
      } finally { window.AndroidWhisper?.acknowledge(probeId); }
    }
  } finally {
    clearTimeout(timer);
    window.AndroidWhisper?.releaseWindowInput?.(cacheKey);
  }
  return { transcript: transcript.sort((a, b) => a.start - b.start), duration, windows: planner.windows };
}

function queueEbookAlignment(book, ebook, quick = false) {
  if (alignmentJobs.has(book.id)) return;
  if (jobs.has(book.id)) activity.stop(book.id);
  const id = crypto.randomUUID();
  const signal = activity.start(id, book.title, 'Queued for ebook matching');
  alignmentJobs.set(book.id, id);
  const { language, whisperBackend, maxAudioMiB } = settings;
  let sampled = false;
  let status = 'Stopped';
  let message = '';
  const stillLinked = () => books.includes(book) && books.includes(ebook) && book.ebookLink?.bookId === ebook.id;
  transcriptionQueue = transcriptionQueue.then(async () => {
    signal.throwIfAborted();
    if (!stillLinked()) return;
    activity.update(id, 'Reading ebook text');
    const text = await ebookText(ebook, signal);
    if (!text.trim()) throw new Error('This ebook has no extractable text.');
    let transcript = book.transcript;
    let duration;
    let sampleWindows;
    if (!transcript?.length) {
      sampled = true;
      activity.update(id, 'Sampling audio');
      ({ transcript, duration, windows: sampleWindows } = await sampleAudiobookAdaptively(
        book, text, id, signal, language.toLowerCase(), quick ? "cpu" : whisperBackend, maxAudioMiB * 1024 * 1024, quick,
      ));
    }
    signal.throwIfAborted();
    if (!stillLinked()) return;
    activity.update(id, 'Matching ebook passages');
    const alignment = matchAudiobook(text, transcript, duration);
    if (!alignment) {
      if (sampled) { book.ebookLink = { ...book.ebookLink, sampledTranscript: transcript }; await saveBook(book); }
      status = 'No strong match';
      message = 'The audio did not match enough ebook passages to assign timings.';
      return;
    }
    const previous = book.ebookLink;
    book.ebookLink = { ...previous, bookId: ebook.id, ...alignment, ...(sampled ? { sampledTranscript: transcript, sampleWindows } : {}) };
    try { await saveBook(book); }
    catch (error) { book.ebookLink = previous; throw error; }
    if (active?.book === book) {
      active.followLinked = true;
      renderTranscript(active);
    }
    status = 'Ebook timing ready';
    message = `${alignment.matches} passages matched · ${alignment.score}% phrase match score.`;
  }).catch(error => {
    if (signal.aborted) return;
    status = 'Matching failed';
    message = error.message;
  }).finally(() => {
    if (sampled) window.AndroidWhisper?.acknowledge(id);
    alignmentJobs.delete(book.id);
    activity.finish(id, status);
    if ($('link-ebook').open && linkingBook === book) {
      updateLinkEditor();
      $('link-ebook-feedback').textContent = message || status;
    } else if (message) notice(message, status === 'Matching failed', 4200);
  });
}

function enqueue(book, engine = settings.engine) {
  if (jobs.has(book.id)) return;
  const device = engine === 'device' && deviceAvailable;
  if (engine === 'device' && !device) {
    notice('On-device Whisper is available in the Android app.', true);
    return;
  }
  let url;
  if (!device) {
    try { url = validateEndpoint(settings.endpoint); }
    catch { notice('Configure the transcription server in Settings.', true); return; }
  }
  const { language, token, maxAudioMiB, whisperBackend } = settings;
  jobs.add(book.id);
  const signal = activity.start(book.id, book.title, 'Queued for transcription');
  updateAudioProgress(book, 0, 'Preparing');
  book.pendingTranscription = engine;
  persist(book);
  notice('Queued transcription for ' + book.title + '.');
  setTranscriptionBusy(book, true);
  let failed = false;
  let stopped = false;
  let started = false;
  signal.addEventListener('abort', () => {
    if (started) return;
    delete book.pendingTranscription;
    persist(book);
  }, { once: true });
  transcriptionQueue = transcriptionQueue.then(async () => {
    signal.throwIfAborted();
    started = true;
    if (!books.includes(book)) return;
    const document = device && window.AndroidFolders?.transcribeDocument ? book.folderFile : undefined;
    const item = document ? undefined : await readBookFiles(book, signal);
    if ((!document && !item) || !books.includes(book)) return;
    if (!document) {
      const audioSize = item.files[0].size;
      if (!audioSize) throw new Error('The audiobook file is empty.');
      if (!(device && window.AndroidWhisper.hasWork(book.id)) && audioSize > maxAudioMiB * 1024 * 1024)
        throw new Error(`Audio exceeds your ${maxAudioMiB} MiB limit. Raise it in Settings → Transcription and retry.`);
    }
    const update = detail => { if (!active || active.book === book) notice('Transcribing ' + book.title + detail); };
    activity.update(book.id, device ? 'On-device transcription' : 'Server transcription');
    update(device ? ' on this device…' : ' on the server…');
    let data;
    if (device) {
      data = await transcribeOnDevice(book.id, item?.files[0], language.toLowerCase(), whisperBackend, (percent, batch, backend) => {
        update(' · ' + (backend || 'On device') + ' · ' + percent + '%');
        updateAudioProgress(book, percent, backend);
        activity.update(book.id, (backend || 'On device') + ' · ' + percent + '%', percent);
        if (!batch.length) return;
        const preview = previews.get(book.id) || [];
        for (const segment of batch) preview.push(segment.text.trim());
        previews.set(book.id, preview);
        if (active?.book === book && $('transcript')) renderTranscript(active);
      }, signal, false, undefined, document);
    } else {
      window.AndroidLibraryWork?.keepRunning("server", true);
      const body = new FormData();
      body.append('file', item.files[0], book.filename);
      if (language) body.append('language', language);
      const response = await fetch(url, { method: 'POST', body,
        headers: token ? { Authorization: 'Bearer ' + token } : {}, redirect: 'error', signal });
      if (!response.ok) {
        const failure = await response.json().catch(() => null);
        if (response.status === 413) throw new Error(typeof failure?.detail === 'string' ? failure.detail : 'The server rejected the audio size.');
        throw new Error('Transcription server returned HTTP ' + response.status + '.');
      }
      data = await response.json();
    }
    signal.throwIfAborted();
    const transcript = normalizeTranscript(data);
    if (!transcript.length) throw new Error('No speech was detected.');
    if (!books.includes(book)) return;
    previews.delete(book.id);
    book.transcript = transcript;
    book.edits = {};
    if (active?.book === book && $('transcript')) renderTranscript(active);
    notice('Transcription ready for ' + book.title + '.', false, 3500);
  }).catch(error => {
    failed = true;
    stopped = signal.aborted || error.name === 'AbortError';
    if (stopped) notice(device ? 'Transcription stopped. Saved chunks are kept.' : 'Server request stopped.', false, 3500);
    else report(error);
  }).finally(async () => {
    activity.finish(book.id, stopped || signal.aborted ? 'Stopped' : failed ? 'Failed' : 'Completed');
    jobs.delete(book.id);
    audioProgress.delete(book.id);
    if (active?.book === book && $('audio-status')) {
      $('audio-status').hidden = true;
      if (!$('transcript').childElementCount) renderTranscript(active);
    }
    if (!device) window.AndroidLibraryWork?.keepRunning("server", false);
    if (previews.delete(book.id) && active?.book === book && $('transcript')) renderTranscript(active);
    delete book.pendingTranscription;
    try {
      if (books.includes(book)) await saveBook(book);
      if (device) {
        if (!failed) window.AndroidWhisper.acknowledge(book.id);
        else window.AndroidWhisper.discard(book.id);
      }
    } catch (error) { report(error); }
    setTranscriptionBusy(book, false);
    const ebook = linkedEbook(book);
    if (!failed && !signal.aborted && books.includes(book) && ebook) queueEbookAlignment(book, ebook);
  });
}

function setTranscriptionBusy(book, busy) {
  if ($('link-ebook').open && linkingBook === book) updateLinkEditor();
  if (active?.book === book && $('transcribe')) {
    $('transcribe').disabled = busy;
    $('import-alignment').disabled = busy;
  }
}

let pdfLoader;
function loadPdf() {
  return pdfLoader ||= Promise.all([import('pdfjs-dist'), import('pdfjs-dist/build/pdf.worker.min.mjs?url')])
    .then(([pdf, worker]) => {
      pdf.GlobalWorkerOptions.workerSrc = worker.default;
      return pdf;
    });
}

const loadTextSections = (book, blob) => book.kind === 'epub' ? epubPages(blob) : plainPages(book.filename, blob);

async function openBook(book, match) {
  const ebook = book.kind === 'audio' && linkedEbook(book);
  const audiobook = ebook ? book : book.kind !== 'audio'
    ? (playback?.book?.ebookLink?.bookId === book.id ? playback.book
      : books.find(candidate => candidate.ebookLink?.bookId === book.id)) : undefined;
  if (ebook) book = ebook;
  closeReader(false);
  const ticket = generation;
  const reader = $('reader');
  const immersive = book.kind !== 'audio';
  const state = active = { book, ticket, pageTicket: 0, tool: 'read', color: '#b64f34', size: 4, immersive, chromeOpen: false };
  $('library').hidden = true;
  reader.hidden = false;
  reader.dataset.kind = book.kind;
  reader.toggleAttribute('data-immersive', immersive);
  window.AndroidLibraryWork?.setImmersive?.(immersive);
  const reflowable = hasTextSections(book);
  reader.innerHTML = `<div id="reader-top-overlay"><header class="reader-head">${iconButton('reader-back', 'back', 'Library')}
    <div class="reader-heading"><small id="reader-kind"></small><h1 id="reader-title"></h1></div>
    <output id="pages-left" hidden></output>
    ${immersive ? iconButton('reading-tools-toggle', 'more', 'Reading tools', 'aria-expanded="false"') : ''}
    ${!immersive ? iconButton('bookmark', 'star', 'Bookmark', 'aria-pressed="false"') : ''}</header>
    ${immersive ? '' : '<div id="reader-progress" class="progress" aria-hidden="true"><span></span></div>'}
    ${reflowable ? readingAppearance : ''}</div>
    ${immersive ? '<div id="reader-progress" class="reading-meter" role="progressbar" aria-label="Reading progress" aria-valuemin="0"><div><span></span></div></div>' : ''}
    <section id="reader-body" aria-label="Book content"${immersive ? ' tabindex="0"' : ''}><p class="muted">Opening book…</p></section>`;
  if (immersive) {
    const top = $('reader-top-overlay');
    const syncPosition = () => {
      const header = top.querySelector('.reader-head');
      const transport = top.querySelector('.linked-reader-transport');
      const bounds = (transport || header).getBoundingClientRect();
      reader.style.setProperty('--reader-head-end', Math.ceil(bounds.bottom - reader.getBoundingClientRect().top + 4) + 'px');
    };
    const observer = new ResizeObserver(syncPosition);
    observer.observe(top);
    state.topObserver = observer;
    toggleReadingChrome(state, false);
    $('reading-tools-toggle').onclick = () => toggleReadingChrome(state);
    const body = $('reader-body');
    body.addEventListener('keydown', event => {
      if (event.target !== body || (event.key !== 'Enter' && event.key !== ' ') || event.repeat) return;
      event.preventDefault();
      toggleReadingChrome(state);
    });
    body.addEventListener('click', () => {
      if (!$('reader').querySelector('.reader-tools')) toggleReadingChrome(state);
    });
    reader.onkeydown = event => {
      if (event.key === 'Escape' && state.chromeOpen && !document.querySelector('dialog[open]')) {
        toggleReadingChrome(state, false);
      }
    };
    body.focus({ preventScroll: true });
  } else reader.onkeydown = null;
  $('reader-back').onclick = () => closeReader();
  $('reader-title').textContent = book.title;
  $('reader-kind').textContent = bookKind(book);
  try {
    const sourceController = new AbortController();
    state.sourceSignal = sourceController.signal;
    state.linkedAudio = audiobook;
    state.dispose = () => sourceController.abort();
    const entry = book.kind === 'audio' && book.folderFile ? { files: [audioSource(book)] } : await readBookFiles(book, sourceController.signal);
    if (ticket !== generation) return;
    if (!entry?.files?.length && !entry?.pageOrder?.length && !entry?.sources?.length) throw new Error('Book files are missing.');
    book.opened = Date.now();
    delete book.readingHidden;
    localStorage.lastBook = book.id;
    if (book.kind !== 'audio') localStorage.lastReading = book.id;
    refreshDock();
    persist(book);
    if (book.kind === 'audio') {
      setupAudio(state, entry.files[0]);
      return;
    }
    if (audiobook) {
      try {
        const audio = audiobook.folderFile ? audioSource(audiobook) : (await openFiles(audiobook.id))?.files?.[0];
        if (ticket !== generation) return;
        if (!audio) throw new Error('Audiobook file is missing.');
        preparePlayback(audiobook, audio);
        installLinkedTransport(state, audiobook);
        refreshDock();
      } catch (error) {
        if (ticket !== generation) return;
        report(error);
      }
    }
    if (book.kind === 'pdf') {
      const pdf = await loadPdf();
      if (ticket !== generation) return;
      const bytes = new Uint8Array(await entry.files[0].arrayBuffer());
      if (ticket !== generation) return;
      const task = pdf.getDocument({ data: bytes, isEvalSupported: false,
        cMapUrl: new URL('/pdf/cmaps/', location.href).href, cMapPacked: true,
        standardFontDataUrl: new URL('/pdf/standard_fonts/', location.href).href });
      const release = state.dispose;
      state.dispose = () => { release?.(); task.destroy().catch(() => {}); };
      state.pdf = await task.promise;
      if (ticket !== generation) return;
      state.count = state.pdf.numPages;
    } else {
      state.pages = entry.sources || (entry.pageOrder ? entry.pageOrder.map(index => ({
        loadImage: () => openComicPage(book.id, index),
      })) : book.kind === 'manga' ? entry.files.map(image => ({
        image: image.type ? image : imageBlob(book.filename, image),
      })) : await loadTextSections(book, entry.files[0]));
      if (ticket !== generation) return;
      state.count = state.pages.length;
    }
    if (book.pageCount !== state.count && (book.folderFile || !book.pageCount)) {
      book.pageCount = state.count;
      persist(book);
    }
    if (reflowable && match && typeof sectionText(state, match.page) === 'string') setHighlightAnchor(state, match);
    setupPages(state);
    if (audiobook && playback?.book === audiobook && (reflowable || state.pdf)) setupReaderFollow(state, audiobook).catch(report);
  } catch (error) {
    if (ticket !== generation) return;
    $('reader-body').textContent = error.message;
    report(error);
  }
}

function setupReadingAppearance(state) {
  const { book } = state;
  const body = $('reader-body');
  const panel = $('reading-appearance');
  const toggle = $('appearance-toggle');
  const smaller = $('text-smaller');
  const larger = $('text-larger');
  const fonts = [...panel.querySelectorAll('[data-reading-font]')];
  const minimum = 80;
  const maximum = 150;
  const clampSize = value => Math.max(minimum, Math.min(maximum, Math.round(value)));
  let size = clampSize(Number(book.readingSize) || 100);
  let font = book.readingFont === 'sans' ? 'sans' : 'serif';
  function updateAppearance() {
    body.style.setProperty('--text-scale', size / 100);
    body.dataset.typeface = font;
    $('reading-scale').value = size + '%';
    smaller.disabled = size <= minimum;
    larger.disabled = size >= maximum;
    for (const button of fonts) button.setAttribute('aria-pressed', String(button.dataset.readingFont === font));
    state.repaginate?.();
  }
  function setSize(value) {
    const next = clampSize(value);
    if (next === size) return;
    size = next;
    book.readingSize = size;
    updateAppearance();
    persist(book);
  }
  smaller.onclick = () => setSize(size - 10);
  larger.onclick = () => setSize(size + 10);
  for (const button of fonts) {
    button.onclick = () => {
      book.readingFont = font = button.dataset.readingFont;
      updateAppearance();
      persist(book);
    };
  }
  toggle.onclick = () => {
    panel.hidden = !panel.hidden;
    toggle.setAttribute('aria-expanded', String(!panel.hidden));
  };
  panel.onkeydown = event => {
    if (event.key !== 'Escape') return;
    event.stopPropagation();
    toggle.click();
    toggle.focus();
  };
  let previewText;
  const stopPinch = attachTextPinch(body, {
    canPinch: () => state.tool === 'read' && !state.turning && !state.paginating && Boolean(body.querySelector('.reflow-page')),
    start() {
      state.pinching = true;
      state.pageTurns?.cancel();
      previewText = body.querySelector('.page-text');
      return size;
    },
    preview: value => previewText?.style.setProperty('--text-scale', clampSize(value) / 100),
    finish(value) {
      previewText?.style.removeProperty('--text-scale');
      previewText = undefined;
      setSize(value);
      queueMicrotask(() => { state.pinching = false; });
    },
  });
  const release = state.dispose;
  state.dispose = () => {
    stopPinch();
    release?.();
  };
  updateAppearance();
}

const displayIndex = state => state.displayPage ?? state.book.page;
const sectionText = (state, section) => state.book.edits[section] ?? state.pages[section]?.text;
const sectionStyles = (state, section) => state.book.edits[section] === undefined ? state.pages[section]?.styles : undefined;
const displayFor = (state, section, offset) => state.displayPages
  ? pageAtAnchor(state.displayPages, section, offset)
  : section;
const bookmarkPosition = key => key.split(':').map(Number);

const bookmarksOn = (state, page) => Object.keys(state.book.marks)
  .filter(key => displayFor(state, ...bookmarkPosition(key)) === page);

function gotoDisplayPage(state, index, match, offset, keepFold = false, fromPlayback = false) {
  const { book, displayPages } = state;
  if (state.paginating || !state.count) return;
  if (!keepFold) state.pageTurns?.cancel();
  const page = Math.max(0, Math.min(state.count - 1, index));
  if (displayPages) {
    const fragment = displayPages[page];
    state.displayPage = page;
    book.page = fragment.section;
    book.pageOffset = offset ?? fragment.start;
  } else book.page = page;
  state.findMatch = match;
  persist(book);
  if (!fromPlayback) state.readingMoved?.();
  return renderPage(state, match);
}

function setHighlightAnchor(state, match) {
  state.book.page = match.page;
  state.book.pageOffset = match.start;
  state.findMatch = match;
  persist(state.book);
}

function editDisplayPage(state) {
  if (state.paginating) return;
  const { book } = state;
  const section = book.page;
  const text = sectionText(state, section);
  const { start = 0, end = text.length } = state.displayPages?.[state.displayPage] || {};
  const original = text.slice(start, end);
  editText(original, value => {
    book.edits[section] = text.slice(0, start) + value + text.slice(end);
    const delta = value.length - original.length;
    if (delta) {
      let prefix = 0;
      while (prefix < original.length && prefix < value.length && original[prefix] === value[prefix]) prefix++;
      let suffix = 0;
      while (suffix < original.length - prefix && suffix < value.length - prefix
        && original[original.length - suffix - 1] === value[value.length - suffix - 1]) suffix++;
      const changedStart = start + prefix;
      const changedEnd = end - suffix;
      const shift = offset => offset <= changedStart ? offset
        : offset >= changedEnd ? offset + delta : Math.min(offset, changedEnd + delta);
      book.pageOffset = shift(book.pageOffset ?? 0);
      book.marks = Object.fromEntries(Object.keys(book.marks).map(key => {
        const [source, offset] = bookmarkPosition(key);
        if (source !== section || !offset) return [key, true];
        return [`${section}:${shift(offset)}`, true];
      }));
      for (const stroke of book.ink[section] || []) {
        if (stroke.anchor !== undefined) stroke.anchor = shift(stroke.anchor);
        for (const property of ['ranges', 'erasedRanges']) {
          if (stroke[property]) stroke[property] = stroke[property].map(range => range.map(shift)).filter(([a, b]) => b > a);
        }
      }
    }
    state.findMatch = undefined;
    persist(book);
    state.refreshFollowText?.();
    state.repaginate?.();
  });
}

function setupPagination(state) {
  const body = $('reader-body');
  const { book } = state;
  let pending;
  let dimensions;
  const viewportKey = () => `${body.clientWidth}x${body.clientHeight}`;
  body.classList.add('reflow-reader');
  state.repaginate = async () => {
    dimensions = viewportKey();
    if (!body.clientWidth || !body.clientHeight) return;
    pending?.abort();
    const controller = pending = new AbortController();
    state.paginating = true;
    state.pageTurns?.cancel();
    try {
      const { pages, height } = await paginateText(body, state.pages.length, index => sectionText(state, index),
        index => sectionStyles(state, index), controller.signal);
      if (controller.signal.aborted || active !== state) return;
      state.displayPages = pages;
      state.pageHeight = height;
      state.count = pages.length;
      state.displayPage = displayFor(state, book.page, book.pageOffset);
      renderPage(state, state.findMatch);
    } catch (error) {
      if (!controller.signal.aborted && active === state) report(error);
    } finally {
      if (pending === controller) state.paginating = false;
    }
  };
  const resizePages = () => {
    if (viewportKey() !== dimensions && active === state && !document.querySelector('dialog[open]')) state.repaginate();
  };
  const observer = new ResizeObserver(resizePages);
  app.addEventListener('close', resizePages, true);
  const release = state.dispose;
  state.dispose = () => {
    pending?.abort();
    observer.disconnect();
    app.removeEventListener('close', resizePages, true);
    release?.();
  };
  observer.observe(body);
  state.repaginate();
}

async function previewPage(state, index, container, signal) {
  if (signal.aborted) return;
  if (state.pdf) {
    const page = await state.pdf.getPage(index + 1);
    if (signal.aborted) return;
    const size = page.getViewport({ scale: 1 });
    const width = Math.min(512, container.clientWidth || 512);
    const height = container.clientHeight || 640;
    const viewport = page.getViewport({ scale: Math.min(1, width / size.width, height / size.height) });
    const canvas = document.createElement('canvas');
    canvas.width = Math.max(1, Math.round(viewport.width));
    canvas.height = Math.max(1, Math.round(viewport.height));
    const task = page.render({ canvasContext: canvas.getContext('2d'), viewport });
    signal.addEventListener('abort', () => task.cancel(), { once: true });
    await task.promise;
    if (!signal.aborted) {
      container.append(canvas);
      if (container.classList.contains('spread-preview')) {
        container.classList.add('facsimile');
        container.style.setProperty('--aspect', size.width / size.height);
        if (state.linkedAudio) await addPdfWordLayer(container, page, index, viewport, canvas, signal);
      }
    }
    return;
  }
  const fragment = state.displayPages?.[index];
  const section = fragment?.section ?? index;
  const content = state.pages[section];
  if (content.image || content.loadImage) {
    const blob = content.image || await content.loadImage();
    if (signal.aborted || !blob) return;
    const image = new Image();
    const url = URL.createObjectURL(blob);
    image.alt = '';
    image.src = url;
    signal.addEventListener('abort', () => URL.revokeObjectURL(url), { once: true });
    await image.decode();
    if (!signal.aborted) {
      if (container.classList.contains('spread-preview')) {
        container.classList.add('facsimile');
        container.style.setProperty('--aspect', image.naturalWidth / image.naturalHeight);
      }
      container.append(image);
    }
  } else {
    const text = document.createElement('div');
    text.className = 'page-text';
    const value = sectionText(state, section);
    renderText(text, value, sectionStyles(state, section), fragment?.start, fragment?.end);
    container.append(text);
  }
}

function setupPages(state) {
  const { book } = state;
  $('pages-left').hidden = false;
  const rtl = book.kind === 'manga' && settings.rtl;
  state.rtl = rtl;
  const toolbar = document.createElement('footer');
  toolbar.className = 'reader-tools';
  const searchable = state.pages?.some(page => typeof page.text === 'string');
  toolbar.innerHTML = pageTools(rtl, Boolean($('reading-appearance')), searchable);
  $('reader').append(toolbar);
  toolbar.inert = !state.chromeOpen;
  const find = $('book-search-open');
  if (find) {
    find.onclick = () => {
      if (state.turning || state.paginating) return;
      const matchPage = match => displayFor(state, match.page, match.start);
      bookSearch.open(book.id, state.pages.length, section => sectionText(state, section), match => {
        gotoDisplayPage(state, matchPage(match), match, match.start);
      }, matchPage);
    };
  }
  const highlights = $('book-highlights-open');
  highlights.hidden = !searchable;
  if (searchable) {
    const sourcePage = match => displayFor(state, match.page, match.start);
    highlights.onclick = () => {
      $('reader-navigation').close();
      bookHighlights.open(book, () => section => sectionText(state, section), match => {
        if (active !== state) return;
        if (state.paginating) setHighlightAnchor(state, match);
        else gotoDisplayPage(state, sourcePage(match), match, match.start);
      }, sourcePage);
    };
  }
  if ($('reading-appearance')) setupReadingAppearance(state);
  const body = $('reader-body');
  const disconnectLayout = installLayout(body, toolbar, state, () => {
    persist(book);
    if (state.repaginate) state.repaginate();
    else renderPage(state);
  });
  const pageTurns = state.pageTurns = attachPageTurns(body, {
    rtl,
    canInteract: () => state.tool === 'read' && !state.pinching && !(state.imageZoom > 1.01) && !state.paginating && (window.visualViewport?.scale ?? 1) <= 1.01,
    canTurn: direction => {
      const page = displayIndex(state) + direction;
      return !state.paginating && !state.pinching && page >= 0 && page < state.count
        && (direction < 0 || body.dataset.layout !== 'spread' || page + 1 < state.count);
    },
    preview: (direction, container, signal) => previewPage(state, Math.max(0, displayIndex(state) + direction * (body.dataset.layout === 'spread' ? 2 : 1)), container, signal),
    commit: (direction, keepFold) => {
      if (active !== state) return;
      return gotoDisplayPage(state, displayIndex(state) + direction * (body.dataset.layout === 'spread' ? 2 : 1), undefined, undefined, keepFold);
    },
    wordTap: (x, y) => {
      if (!state.seekWord) return false;
      const hit = tappedWord(x, y);
      if (!hit) return false;
      const fragment = state.displayPages?.[displayIndex(state) + (hit.spread ? 1 : 0)];
      return state.seekWord(fragment?.section ?? (hit.pdfPage ?? book.page), (fragment?.start ?? 0) + hit.offset);
    },
    centerTap: () => toggleReadingChrome(state),
    setTurning: turning => { state.turning = turning; },
  });
  const { turn } = pageTurns;
  $('previous-page').onclick = () => turn(rtl ? 1 : -1);
  $('next-page').onclick = () => turn(rtl ? -1 : 1);
  const navigation = $('reader-navigation');
  $('page-position').onclick = () => {
    if (state.paginating) return;
    $('jump-page').value = displayIndex(state) + 1;
    navigation.showModal();
    $('jump-page').focus();
    $('jump-page').select();
  };
  $('reader-navigation-form').onsubmit = event => {
    event.preventDefault();
    const page = $('jump-page').valueAsNumber;
    navigation.close();
    gotoDisplayPage(state, page - 1);
  };
  $('page-marks').onchange = event => {
    if (!event.target.value) return;
    const [section, offset] = bookmarkPosition(event.target.value);
    navigation.close();
    gotoDisplayPage(state, displayFor(state, section, offset), undefined, offset);
  };
  $('bookmark').onclick = () => {
    if (state.paginating) return;
    const page = displayIndex(state);
    const [existing] = bookmarksOn(state, page);
    if (existing !== undefined) delete book.marks[existing];
    else {
      const fragment = state.displayPages?.[page];
      const key = fragment?.start ? `${fragment.section}:${fragment.start}` : String(book.page);
      book.marks[key] = true;
    }
    persist(book);
    updatePageNav(state);
  };
  const panel = $('tray-panel');
  const normalTools = toolbar.querySelector('.reader-toolbar');
  function selectTool(tool) {
    state.pageTurns?.cancel();
    state.tool = tool;
    const drawing = tool !== 'read';
    $('reader-body').classList.toggle('drawing', drawing);
    normalTools.hidden = drawing;
    panel.hidden = !drawing;
    for (const button of $('ink-tools').querySelectorAll('[data-tool]')) {
      button.setAttribute('aria-pressed', button.dataset.tool === tool);
    }
  }
  $('toggle-tools').onclick = () => {
    if ($('appearance-toggle')?.getAttribute('aria-expanded') === 'true') $('appearance-toggle').click();
    selectTool('pen');
    $('pen-tool').focus({ preventScroll: true });
  };
  $('stop-drawing').onclick = () => {
    selectTool('read');
    $('toggle-tools').focus({ preventScroll: true });
  };
  $('ink-tools').onclick = event => {
    const button = event.target.closest('[data-tool]');
    if (button) selectTool(button.dataset.tool);
  };
  $('ink-color').oninput = event => { state.color = event.target.value; };
  $('ink-size').oninput = event => { state.size = Number(event.target.value); };
  $('edit-page').onclick = () => {
    navigation.close();
    editDisplayPage(state);
  };
  state.keydown = event => {
    if (state.tool !== 'read' || document.querySelector('dialog[open]')
      || ['INPUT', 'TEXTAREA', 'SELECT'].includes(event.target.tagName)) return;
    if (find && (event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'f') {
      event.preventDefault();
      find.click();
      return;
    }
    if (event.key === 'ArrowLeft') turn(rtl ? 1 : -1);
    if (event.key === 'ArrowRight') turn(rtl ? -1 : 1);
  };
  document.addEventListener('keydown', state.keydown);
  const release = state.dispose;
  state.dispose = () => {
    disconnectLayout();
    pageTurns.disconnect();
    document.removeEventListener('keydown', state.keydown);
    release?.();
  };
  book.page = Math.max(0, Math.min(state.count - 1, book.page));
  if ($('reading-appearance')) setupPagination(state);
  else renderPage(state);
}

async function setupReaderFollow(state, audiobook) {
  const pdfSections = state.pdf && await readPdfSections(state.pdf, state.sourceSignal);
  if (active !== state) return;
  let starts;
  let text;
  let link;
  let speech;
  let transcript;
  let cues = [];
  let silence = [];
  let following = true;
  let confidenceSurfaces = [];
  const sentenceSegmenter = typeof Intl.Segmenter === 'function'
    ? new Intl.Segmenter(undefined, { granularity: 'sentence' }) : undefined;
  let highlighted;
  let browsing = false;
  const button = document.createElement('button');
  button.type = 'button';
  button.innerHTML = icon('audio') + '<span>Follow audiobook</span>';
  button.setAttribute('aria-pressed', 'true');
  function setBrowsing(value) {
    browsing = value;
    button.innerHTML = icon('audio') + (browsing ? '<span>Back to the voice</span>' : '<span>Follow audiobook</span>');
  }
  const refine = document.createElement('button');
  refine.type = 'button';
  refine.innerHTML = icon('refresh') + '<span>Refine timing here</span>';
  const followPlayback = document.createElement('button');
  followPlayback.type = 'button';
  followPlayback.textContent = 'Check live narration';
  followPlayback.hidden = !audioElement.captureStream || !window.AndroidWhisper;
  followPlayback.onclick = () => refine.onclick(true);
  const timingWork = new AbortController();
  const automatic = document.createElement('button');
  automatic.type = 'button';
  automatic.textContent = 'Auto-sync narration';
  automatic.hidden = followPlayback.hidden;
  let autoSync = localStorage.getItem('autoSyncNarration') !== 'off';
  const ctcToggle = document.createElement('button');
  ctcToggle.type = 'button';
  ctcToggle.textContent = 'Auto CTC';
  ctcToggle.hidden = !audiobook.folderFile || !window.AndroidFolders?.alignCtc;
  let ctcEnabled = localStorage.getItem('autoCtcNarration') === 'on';
  let ctcRetryAt = 0;
  ctcToggle.setAttribute('aria-pressed', String(ctcEnabled));
  ctcToggle.onclick = () => {
    ctcEnabled = !ctcEnabled;
    localStorage.setItem('autoCtcNarration', ctcEnabled ? 'on' : 'off');
    ctcToggle.setAttribute('aria-pressed', String(ctcEnabled));
    nextLiveCheck = 0;
    ctcRetryAt = 0;
    if (!ctcEnabled) liveCheck?.abort();
  };
  let nextLiveCheck = 0;
  let liveCheck;
  let lastAhead;
  let tryLive = false;
  const weakChecks = new Map();
  const checkBucket = time => Math.floor(time / 12);
  automatic.setAttribute('aria-pressed', String(autoSync));
  automatic.onclick = () => {
    autoSync = !autoSync;
    localStorage.setItem('autoSyncNarration', autoSync ? 'on' : 'off');
    automatic.setAttribute('aria-pressed', String(autoSync));
    nextLiveCheck = 0;
    if (!autoSync) liveCheck?.abort();
  };
  refine.hidden = !window.AndroidWhisper?.startWindow;
  function offsetAtTime(time) {
    const index = lastStartedIndex(cues, time);
    const cue = cues[index];
    if (cue && time <= cue.end) return cue.offset;
    return estimateNarrationGap(speech, cue, cues[index + 1], time, 'offset', silence);
  }

  async function tryAheadCtc(center, reference, signal) {
    const begin = offsetAtTime(center - 4.5);
    const end = offsetAtTime(center + 4.5);
    if (!Number.isFinite(begin) || !Number.isFinite(end) || end <= begin) return false;
    const first = speech.wordAt(begin);
    const last = speech.wordAt(end);
    if (!first || !last) return false;
    const excerpt = text.slice(first.offset, last.endOffset);
    if (excerpt.length < 24 || excerpt.length > 230) return false;
    const id = crypto.randomUUID();
    const bridge = window.AndroidFolders;
    if (!bridge.alignCtc(reference.tree, reference.documentId, id, center, excerpt)) return false;
    try {
      const deadline = performance.now() + 23000;
      while (performance.now() < deadline) {
        signal.throwIfAborted();
        const response = bridge.takeCtc(id);
        if (!response) {
          await new Promise(resolve => setTimeout(resolve, 300));
          continue;
        }
        const result = JSON.parse(response);
        if (!ctcEnabled || result.format !== 'alessandria-ctc-v1' || result.reference !== excerpt
          || !result.cues?.length || Math.abs(result.cues[0].start - (center - 4.5)) > 6
          || Math.abs(result.cues.at(-1).end - (center + 4.5)) > 6) return false;
        signal.throwIfAborted();
        await importCtcTiming(audiobook, result, text, true);
        return true;
      }
    } finally { bridge.discardCtc(id); }
    return false;
  }

  refine.onclick = async (live) => {
    if (refine.disabled) return;
    const ahead = typeof live === "number" && Number.isFinite(live);
    const background = ahead || live === "automatic";
    const capture = live === "automatic" || live === true;
    if (capture && audioElement.paused) { notice('Start playback before checking live narration.', false, 2500); return; }
    const center = ahead ? live : audioElement.currentTime;
    const run = background ? new AbortController() : timingWork;
    const abortRun = () => run.abort();
    if (background) {
      liveCheck = run;
      timingWork.signal.addEventListener('abort', abortRun, { once: true });
    }
    const id = crypto.randomUUID();
    const reference = audiobook.folderFile;
    const originalLink = audiobook.ebookLink;
    refine.disabled = followPlayback.disabled = true;
    refine.textContent = 'Checking narration…';
    try {
      if (ahead && ctcEnabled && reference && !ctcToggle.hidden && performance.now() >= ctcRetryAt) {
        if (await tryAheadCtc(center, reference, run.signal)) return;
        ctcRetryAt = performance.now() + 8000;
      }
      run.signal.throwIfAborted();
      const blob = reference ? undefined : (await openFiles(audiobook.id))?.files?.[0];
      if (!reference && !blob) throw new Error('Audiobook file is unavailable.');
      const language = (settings.language || '').toLowerCase();
      let opening = capture ? await playbackAudioWindow(audioElement, run.signal) : undefined;
      if (!capture && reference && center < 40 && /\.mp3$/i.test(audiobook.filename) && globalThis.OfflineAudioContext) {
        try { opening = await openingAudioWindow(audioSource(audiobook), center, run.signal); }
        catch { run.signal.throwIfAborted(); }
      }
      const result = await transcribeOnDevice(id, opening?.blob ?? blob, language, background ? "cpu" : settings.whisperBackend,
        () => {}, run.signal, false, opening ? undefined
          : { center, seconds: 24, document: reference, bookId: reference ? undefined : id });
      run.signal.throwIfAborted();
      if (originalLink !== audiobook.ebookLink) return;
      const segments = normalizeTranscript(result);
      const exact = orderedCues(alignTimedWords(text, segments));
      const guided = (capture || ahead) && exact.length < 24 ? guideNarration(text, segments) : [];
      const recognized = guided.length > exact.length ? guided : exact;
      const evidence = verifyNarrationWindow(text, segments, recognized);
      if (!evidence || evidence.errorRate > .25) {
        const description = evidence
          ? `Speech and ebook differ in this clip (${Math.round(evidence.errorRate * 100)}% word error).`
          : 'Too little matching speech to verify this clip.';
        if (background) {
          weakChecks.set(checkBucket(center), performance.now() + 90000);
          if (weakChecks.size > 64) weakChecks.delete(weakChecks.keys().next().value);
          automatic.title = description;
        }
        throw new Error(description);
      }
      const playbackCues = (originalLink.repairWindows ?? []).filter(window => window.live).flatMap(window => window.cues);
      const measured = ahead ? playbackCues : alignTimedWords(text, transcript);
      const correction = opening?.start ?? calibrateWindow(recognized, measured);
      const verified = recognized.map(cue => ({ ...cue, start: cue.start + correction, end: cue.end + correction }))
        .filter(cue => cue.start >= 0);
      const pauses = (result.pauses ?? []).map(([start, end]) => [start + correction, end + correction]);
      const first = verified[0];
      const last = verified.at(-1);
      if (verified.length < 12 || center < first.start - (capture ? 10 : 4) || center > last.end + 4)
        throw new Error('Could not confirm the passage at this position.');
      if (ahead) {
        const previous = cues[lastStartedIndex(cues, first.start - 18)];
        const following = cues[lastStartedIndex(cues, last.end + 18) + 1];
        if ((previous && previous.offset >= first.offset) || (following && following.offset <= last.offset))
          throw new Error('Ahead sample disagrees with nearby timing.');
      }
      const previousWindows = (originalLink.repairWindows ?? []).flatMap(window => {
        if (window.ctc || (window.live && !capture)) return [window];
        const keep = window.cues.filter(cue =>
          (cue.end <= first.start || cue.start >= last.end)
          && (cue.endOffset <= first.offset || cue.offset >= last.endOffset));
        // Preserve the tails as separate windows, so the discarded overlap
        // does not retain precedence over fresh cues.
        const left = keep.filter(cue => cue.end <= first.start && cue.endOffset <= first.offset);
        const right = keep.filter(cue => cue.start >= last.end && cue.offset >= last.endOffset);
        return [left, right].filter(cues => cues.length).map(cues => ({ ...window, cues }));
      });
      const revision = { ...originalLink, repairWindows: [...previousWindows, { cues: verified, refined: true, pauses, live: capture }] };
      audiobook.ebookLink = revision;
      try { await saveBook(audiobook); }
      catch (error) { if (audiobook.ebookLink === revision) audiobook.ebookLink = originalLink; throw error; }
      sync();
      if (ahead) tryLive = false;
      weakChecks.delete(checkBucket(center));
      automatic.title = '';
      if (!background) notice('Timing refined for this passage.', false, 2200);
    } catch (error) {
      if (ahead && !run.signal.aborted && error.name !== "AbortError") tryLive = true;
      if (!background && !run.signal.aborted && error.name !== "AbortError") report(error);
    } finally {
      if (background) {
        timingWork.signal.removeEventListener('abort', abortRun);
        liveCheck = undefined;
      }
      window.AndroidWhisper.discard(id);
      window.AndroidWhisper.releaseWindowInput?.(id);
      refine.disabled = followPlayback.disabled = false;
      refine.innerHTML = icon('refresh') + '<span>Refine timing here</span>';
    }
  };
  let correctionTime;
  const correct = document.createElement('button');
  correct.type = 'button';
  correct.textContent = 'Set spoken word';
  correct.setAttribute('aria-pressed', 'false');
  function clearCorrection() {
    correctionTime = undefined;
    correct.setAttribute('aria-pressed', 'false');
  }
  correct.onclick = () => {
    if (correctionTime !== undefined) { clearCorrection(); return; }
    if (playback?.book !== audiobook || audioElement.seeking) return;
    audioElement.pause();
    correctionTime = audioElement.currentTime;
    correct.setAttribute('aria-pressed', 'true');
    notice('Tap the word you just heard to set its timing.', false, 4500);
  };
  $('reader').querySelector('.reader-toolbar').append(button, refine, followPlayback, automatic, ctcToggle, correct);

  function rebuild() {
    link = audiobook.ebookLink;
    transcript = audiobook.transcript?.length ? audiobook.transcript : link?.sampledTranscript;
    starts = [];
    let length = 0;
    const sections = (pdfSections || state.pages).map((_, index) => {
      const section = pdfSections?.[index] ?? sectionText(state, index) ?? '';
      starts.push(length);
      length += section.length + 2;
      return section;
    });
    text = sections.join('\n\n');

    const stored = [];
    let cursor = 0;
    for (const passage of link?.passages ?? []) {
      const exact = Number.isInteger(passage.offset) && passage.offset >= cursor && text.startsWith(passage.text, passage.offset);
      const position = exact ? passage.offset : text.indexOf(passage.text, cursor);
      if (position < 0 || (!exact && text.indexOf(passage.text, position + 1) >= 0)) continue;
      cursor = position + passage.text.length;
      for (const word of timedPassageWords(passage)) {
        stored.push({ ...word, offset: position + word.offset, endOffset: position + word.endOffset });
      }
    }
    const windows = (link?.repairWindows ?? []).map(window => ({
      ...window,
      cues: window.cues.filter(cue =>
        text.slice(cue.offset, cue.endOffset).normalize('NFKC').toLowerCase() === cue.word),
    })).filter(window => window.cues.length);
    // Older builds stored overlapping windows. Prefer playback-clock evidence,
    // then the most recent refinement, and discard contradictory older cues.
    const timingPriority = window => window.ctc ? 2 : Number(Boolean(window.live));
    const preferred = [...windows].reverse().sort((a, b) => timingPriority(b) - timingPriority(a));
    const repaired = [];
    const refined = [];
    const liveWindows = windows.filter(window => window.live);
    for (const window of preferred) {
      // Legacy window timestamps used extractor seek time. If they imply
      // an implausibly slow or fast stretch next to actual playback, use
      // the verified windows and sampled transcript to bridge instead.
      if (!window.live && !window.refined && liveWindows.some(live => {
        const first = window.cues[0];
        const last = window.cues.at(-1);
        const liveFirst = live.cues[0];
        const liveLast = live.cues.at(-1);
        const [left, right] = first.start >= liveLast.end ? [liveLast, first] : [last, liveFirst];
        const seconds = right.start - left.end;
        const pace = (right.offset - left.endOffset) / seconds;
        return seconds > 4 && seconds <= 180 && (pace < 5 || pace > 35);
      })) continue;
      const cues = window.cues.filter(cue => refined.every(({ first, last }) =>
        (cue.end <= first.start && cue.endOffset <= first.offset)
        || (cue.start >= last.end && cue.offset >= last.endOffset)));
      if (!cues.length) continue;
      repaired.push(...cues);
      if (window.refined || window.live) {
        // A retained window can have a tail on each side of a newer one.
        // Leave those tails separate so they do not swallow the newer window.
        let first = cues[0];
        let last = first;
        for (const cue of cues.slice(1)) {
          if (refined.some(region => last.end <= region.first.start && region.last.end <= cue.start)) {
            refined.push({ first, last });
            first = cue;
          }
          last = cue;
        }
        refined.push({ first, last });
      }
    }
    const manual = (link?.spokenWordCorrections ?? []).filter(cue =>
      text.slice(cue.offset, cue.endOffset).normalize('NFKC').toLowerCase() === cue.word);
    const baseline = [...alignTimedWords(text, transcript), ...stored.filter(cue => !cue.estimated)];
    // Replace old matches inside freshly verified audio or ebook spans.
    const allMeasured = [...baseline.filter(cue => !refined.some(({ first, last }) =>
      (cue.start >= first.start && cue.start <= last.end)
      || (cue.offset >= first.offset && cue.offset < last.endOffset))), ...repaired];
    const measured = orderedCues([...allMeasured.filter(cue => manual.every(anchor =>
      (cue.offset < anchor.offset && cue.start < anchor.start)
      || (cue.offset > anchor.offset && cue.start > anchor.start))), ...manual]);
    speech = narrationClock(text, undefined, measured);
    const rates = [];
    const localRates = [];
    for (let i = 12; i < measured.length; i += 12) {
      const before = measured[i - 12];
      const after = measured[i];
      const seconds = after.start - before.start;
      if (seconds < 1.5 || seconds > 16) continue;
      const rate = (speech.unitsAt(after.offset) - speech.unitsAt(before.offset)) / seconds;
      if (rate >= 1 && rate <= 12) {
        rates.push(rate);
        localRates.push({ start: (before.start + after.start) / 2, rate });
      }
    }
    if (rates.length) {
      rates.sort((a, b) => a - b);
      speech.unitsPerSecond = rates[Math.floor(rates.length / 2)];
      speech.rateAt = time => {
        const i = lastStartedIndex(localRates, time);
        const nearby = localRates.slice(Math.max(0, i - 4), i + 6)
          .filter(sample => Math.abs(sample.start - time) <= 35)
          .map(sample => sample.rate).sort((a, b) => a - b);
        return nearby.length >= 3 ? nearby[nearby.length >> 1] : speech.unitsPerSecond;
      };
    }
    // Approximate passage timings fill gaps without displacing measured words.
    const extra = stored.filter(cue => {
      if (!cue.estimated) return false;
      const index = lastStartedIndex(measured, cue.start);
      const before = measured[index];
      const after = measured[index + 1];
      if (before && after) return false;
      if ((before && cue.offset <= before.offset) || (after && cue.offset >= after.offset)) return false;
      return (!before || cue.start - before.end > 2) && (!after || after.start - cue.end > 2);
    });
    cues = orderedCues([...measured, ...extra]);
    silence = (link?.repairWindows ?? []).flatMap(window =>
      (window.pauses ?? []).filter(([start, end]) => start >= window.cues[0]?.start && end <= window.cues.at(-1)?.end))
      .sort((a, b) => a[0] - b[0]);
    clearHighlight();
    clearConfidence();
  }
  state.refreshFollowText = rebuild;
  rebuild();

  function refreshTimings() {
    const current = audiobook.transcript?.length ? audiobook.transcript : audiobook.ebookLink?.sampledTranscript;
    if (link !== audiobook.ebookLink || transcript !== current) rebuild();
  }

  function clearHighlight() {
    if (highlighted) globalThis.CSS?.highlights?.delete(highlighted.name);
    highlighted = undefined;
  }

  function clearConfidence() {
    globalThis.CSS?.highlights?.delete('timing-confirmed-text');
    globalThis.CSS?.highlights?.delete('timing-estimated-text');
    globalThis.CSS?.highlights?.delete('timing-unavailable-text');
    confidenceSurfaces = [];
  }

  function confirmedCue(cue) {
    return cue && !cue.estimated && (cue.confidence ?? 1) >= .7;
  }

  function sentenceConfidence(segment, first) {
    for (const word of segment.matchAll(/[\p{L}\p{N}][\p{L}\p{N}\p{M}]*/gu)) {
      const start = first + word.index;
      const end = start + word[0].length;
      const cue = cues[lastStartedIndex(cues, start, item => item.offset)];
      if (!confirmedCue(cue) || cue.endOffset < end) return false;
    }
    return true;
  }

  function timingAtOffset(offset) {
    const index = lastStartedIndex(cues, offset, cue => cue.offset);
    const before = cues[index];
    if (before && offset < before.endOffset) return before.start;
    const after = cues[index + 1];
    return estimateNarrationGap(speech, before, after, speech.unitsAt(offset), 'time', silence);
  }

  function nextUnverifiedSentence(attempted) {
    const currentTime = audioElement.currentTime;
    const spoken = offsetAtTime(currentTime) ?? cues[0]?.offset;
    if (!sentenceSegmenter || !Number.isFinite(spoken)) return { incomplete: true };
    const firstSection = lastStartedIndex(starts, spoken, value => value);
    const firstPage = displayFor(state, firstSection, spoken - starts[firstSection]);
    const stopPage = firstPage + 3;
    const boundary = state.displayPages?.[stopPage];
    const end = boundary ? starts[boundary.section] + boundary.start
      : state.displayPages ? text.length : starts[stopPage] ?? text.length;
    let incomplete = false;
    for (let section = firstSection; section < starts.length && starts[section] < end; section++) {
      const base = starts[section];
      for (const { index, segment } of sentenceSegmenter.segment(text.slice(base, starts[section + 1] ?? text.length))) {
        const first = base + index;
        if (first >= end) break;
        if (first + segment.length <= spoken || sentenceConfidence(segment, first)) continue;
        incomplete = true;
        const center = timingAtOffset(first + segment.length / 2);
        if (Number.isFinite(center) && center >= currentTime - 6 &&
          attempted.every(previous => Math.abs(previous - center) >= 10)) return { center, incomplete };
      }
    }
    return { incomplete };
  }

  let preparing = false;
  let estimatesAt;
  state.prepareLinkedPlayback = async () => {
    if (preparing) return;
    if (!autoSync || automatic.hidden || estimatesAt === audioElement.currentTime) {
      estimatesAt = undefined;
      await audioElement.play();
      return;
    }
    const original = audioElement.currentTime;
    const status = $('linked-preparation');
    const attempted = [];
    preparing = true;
    status.hidden = false;
    try {
      for (let i = 0; i < 6; i++) {
        if (active !== state || audioElement.currentTime !== original || !audioElement.paused) return;
        refreshTimings();
        const { center, incomplete } = nextUnverifiedSentence(attempted);
        if (!incomplete) {
          status.hidden = true;
          await audioElement.play();
          return;
        }
        if (center === undefined || refine.disabled || jobs.has(audiobook.id) || alignmentJobs.has(audiobook.id)) break;
        status.textContent = `Preparing the next three pages · check ${i + 1} of 6`;
        attempted.push(center);
        await refine.onclick(center);
      }
      if (active !== state || audioElement.currentTime !== original || !audioElement.paused) return;
      refreshTimings();
      if (!nextUnverifiedSentence([]).incomplete) {
        status.hidden = true;
        await audioElement.play();
        return;
      }
      estimatesAt = original;
      status.textContent = 'Some sentences are still grey. Press Play again to continue with estimates.';
    } finally { preparing = false; }
  };

  function paintConfidence() {
    if (!sentenceSegmenter || !globalThis.Highlight || !CSS.highlights || pdfSections) return;
    const elements = [...$('reader-body').querySelectorAll('.surface .page-text')];
    if (elements.length === confidenceSurfaces.length && elements.every((el, i) => el === confidenceSurfaces[i])) return;
    clearConfidence();
    confidenceSurfaces = elements;
    const confirmedWords = new Highlight();
    confirmedWords.priority = 1;
    const estimates = new Highlight();
    const unavailable = new Highlight();
    for (const [i, element] of elements.entries()) {
      const fragment = state.displayPages?.[displayIndex(state) + i];
      const section = fragment?.section ?? state.book.page + i;
      const sectionStart = starts[section];
      if (!Number.isFinite(sectionStart)) continue;
      const pageStart = sectionStart + (fragment?.start ?? 0);
      const pageEnd = pageStart + element.textContent.length;
      const wholeSection = text.slice(sectionStart, starts[section + 1] ?? text.length);
      const offsets = textOffsets(element);
      for (const { index, segment } of sentenceSegmenter.segment(wholeSection)) {
        const first = sectionStart + index;
        const last = first + segment.length;
        if (last <= pageStart) continue;
        if (first >= pageEnd) break;
        if (sentenceConfidence(segment, first)) continue;
        let cursor = Math.max(0, lastStartedIndex(cues, Math.max(first, pageStart), cue => cue.offset));
        let confirmed = false;
        for (; cursor < cues.length && cues[cursor].offset < Math.min(last, pageEnd); cursor++) {
          const cue = cues[cursor];
          if (!confirmedCue(cue) || cue.offset < first || cue.endOffset <= pageStart) continue;
          confirmed = true;
          const range = offsets.range(Math.max(cue.offset, pageStart) - pageStart, Math.min(cue.endOffset, pageEnd) - pageStart);
          if (range) confirmedWords.add(range);
        }
        const mid = (first + last) / 2;
        const before = lastStartedIndex(cues, mid, cue => cue.offset);
        const measuredNearby = Number.isFinite(estimateNarrationGap(
          speech, cues[before], cues[before + 1], speech.unitsAt(mid), 'time', silence));
        const range = offsets.range(Math.max(first, pageStart) - pageStart, Math.min(last, pageEnd) - pageStart);
        if (range) (confirmed || measuredNearby ? estimates : unavailable).add(range);
      }
    }
    CSS.highlights.set('timing-estimated-text', estimates);
    CSS.highlights.set('timing-unavailable-text', unavailable);
    CSS.highlights.set('timing-confirmed-text', confirmedWords);
  }

  function highlight(word, section, page, estimated = false) {
    const second = page !== displayIndex(state);
    const surface = $('reader-body').querySelector(second ? '.spread-preview' : '.surface');
    const name = estimated || word.estimated || (word.confidence ?? 1) < .7 ? 'estimated-spoken-word' : 'spoken-word';
    if (!surface || (highlighted?.word === word && highlighted.surface === surface && highlighted.name === name)) return;
    clearHighlight();
    const relative = word.offset - starts[section];
    const end = word.endOffset - starts[section];
    const fragment = state.displayPages?.[page];
    const element = pdfSections
      ? [...surface.querySelectorAll('[data-text-offset]')].find(span => {
          const start = Number(span.dataset.textOffset);
          return relative >= start && end <= start + span.textContent.length;
        })
      : surface.querySelector('.page-text');
    const start = fragment?.start ?? Number(element?.dataset.textOffset || 0);
    const range = element && textOffsets(element).range(relative - start, end - start);
    if (range && globalThis.Highlight && CSS.highlights) {
      const current = new Highlight(range);
      current.priority = 2;
      CSS.highlights.set(name, current);
      highlighted = { word, surface, name };
    }
  }

  function playAt(time) {
    if (playback?.book !== audiobook) return;
    following = true;
    button.setAttribute('aria-pressed', 'true');
    setBrowsing(false);
    state.wordSeekAt = performance.now();
    pendingSeek = { book: audiobook, time };
    if (audioElement.readyState) seekPendingAudio();
    audioElement.play().catch(report);
  }

  function sync() {
    refreshTimings();
    if (correctionTime !== undefined || active !== state || playback?.book !== audiobook || audioElement.seeking || state.paginating ||
        state.turning || state.pinching || state.cancelPendingPage || state.tool !== 'read' || document.querySelector('dialog[open]')) return;
    paintConfidence();
    const time = audioElement.currentTime;
    const cueIndex = lastStartedIndex(cues, time);
    const word = cues[cueIndex];
    const next = cues[cueIndex + 1];
    // Between consecutive words the script has nothing else to highlight.
    // Hold the preceding word until the next timestamp, including across pages.
    const betweenNeighbors = word && next && next.offset >= word.endOffset
      && next.offset - word.endOffset <= 64
      && !/[\p{L}\p{N}]/u.test(text.slice(word.endOffset, next.offset));
    const pause = silence[lastStartedIndex(silence, time, item => item[0])];
    const isQuiet = pause && time < pause[1];
    // Hold through measured silence. A long unsupported timestamp gap can
    // contain continuing speech, so a stale word should not mask that gap.
    const timed = word && (time <= word.end || (betweenNeighbors && (isQuiet || time - word.end <= .75)))
      ? word : undefined;
    // Opening credits often have no counterpart in the ebook. Extrapolating
    // backward from chapter one would highlight unrelated front matter.
    if (!word) {
      clearHighlight();
      if (time === 0 && following && displayIndex(state) > 0 && !browsing) {
        gotoDisplayPage(state, 0, undefined, 0, false, true);
      }
      return;
    }
    const estimatedOffset = timed ? undefined : estimateNarrationGap(speech, word, next, time, 'offset', silence);
    const inferred = estimatedOffset === undefined ? undefined : speech.wordAt(estimatedOffset);
    const expected = timed?.offset ?? inferred?.offset;
    if (!timed && !inferred) {
      clearHighlight();
      return;
    }
    const section = lastStartedIndex(starts, expected, value => value);
    const anchor = Math.max(0, expected - starts[section]);
    const page = displayFor(state, section, anchor);
    const current = displayIndex(state);
    const second = $('reader-body').dataset.layout === 'spread' && page === current + 1;

    if (page !== current && !second) {
      clearHighlight();
      if (following && !browsing) {
        gotoDisplayPage(state, page, undefined, anchor, false, true);
      }
    } else {
      if (browsing) setBrowsing(false);
      if (timed || inferred) highlight(timed || inferred, section, page, Boolean(inferred));
      else clearHighlight();
    }
  }

  state.seekWord = (section, offset) => {
    refreshTimings();
    const target = starts[section] + offset;
    if (correctionTime !== undefined) {
      const word = speech.wordAt(target);
      const time = correctionTime;
      clearCorrection();
      if (!word) return true;
      const previous = audiobook.ebookLink;
      const corrections = (previous.spokenWordCorrections ?? []).filter(anchor =>
        (anchor.offset < word.offset && anchor.start < time)
        || (anchor.offset > word.offset && anchor.start > time));
      const revision = { ...previous, spokenWordCorrections: [
        ...corrections, { ...word, start: time, end: time + .15 },
      ] };
      audiobook.ebookLink = revision;
      saveBook(audiobook).then(() => notice('Spoken word timing saved.', false, 2200)).catch(error => {
        if (audiobook.ebookLink === revision) audiobook.ebookLink = previous;
        report(error);
      });
      setBrowsing(false);
      sync();
      return true;
    }
    const index = lastStartedIndex(cues, target, cue => cue.offset);
    const before = cues[index];
    const after = cues[index + 1];
    const direct = before && target >= before.offset && target < before.endOffset;
    const tapped = speech.wordAt(target);
    // Seek inside the estimated word so decoder rounding at its leading
    // boundary doesn't select the previous word.
    const inside = tapped ? tapped.offset + (tapped.endOffset - tapped.offset) * .35 : target;
    const approximate = estimateNarrationGap(speech, before, after, speech.unitsAt(inside), 'time', silence);
    const position = direct ? before.start : approximate;
    if (Number.isFinite(position)
      && (direct || (before && after))) {
      playAt(position);
      if (!direct || before.estimated) notice('Estimated audiobook position', false, 1800);
      return true;
    }
    notice('No reliable timing here. Retry sampled matching in Audiobook link and timing.', false, 3000);
    return true;
  };
  state.readingMoved = () => {
    if (following) setBrowsing(true);
  };
  const onSeeking = () => {
    estimatesAt = undefined;
    if ($('linked-preparation')) $('linked-preparation').hidden = true;
    nextLiveCheck = 0;
    lastAhead = undefined;
    tryLive = false;
    liveCheck?.abort();
    setBrowsing(false);
  };
  button.onclick = () => {
    if (browsing) {
      setBrowsing(false);
      sync();
      return;
    }
    following = !following;
    button.setAttribute('aria-pressed', String(following));
    if (following) { setBrowsing(false); sync(); }
  };
  // Follow the audio clock independently of the browser's variable
  // timeupdate cadence, which can miss short words under load.
  let frame;
  let lastSync = -Infinity;
  function tick(now) {
    frame = undefined;
    if (audioElement.paused || active !== state) return;
    if (now - lastSync >= 65) { lastSync = now; sync(); }
    const position = audioElement.currentTime;
    if (autoSync && !automatic.hidden && following && !browsing && !refine.disabled && !audioElement.seeking
      && audioElement.playbackRate === 1 && position >= nextLiveCheck && audioElement.readyState >= 3
      && !alignmentJobs.has(audiobook.id) && !jobs.has(audiobook.id)) {
      // Pagination supplies the next three page boundaries. Use a time
      // fallback when a boundary is outside the verified timing map.
      const stopPage = displayIndex(state) + 4;
      const fragment = state.displayPages?.[stopPage];
      const offset = fragment ? starts[fragment.section] + fragment.start
        : state.displayPages ? undefined : starts[stopPage];
      const edge = offset === undefined ? -1 : lastStartedIndex(cues, offset, cue => cue.offset);
      const boundary = cues[edge];
      const boundaryTime = offset !== undefined && boundary
        ? (offset < boundary.endOffset ? boundary.start
          : estimateNarrationGap(speech, boundary, cues[edge + 1], speech.unitsAt(offset), 'time', silence))
        : undefined;
      const horizon = Number.isFinite(boundaryTime) && boundaryTime > position
        ? Math.max(18, Math.min(120, boundaryTime - position)) : 90;
      const lead = ctcEnabled && !ctcToggle.hidden ? 22 : 10;
      const center = narrationAhead(cues, position, audioElement.duration, Math.max(horizon, lead + 8), lead,
        target => performance.now() >= (weakChecks.get(checkBucket(target)) ?? 0)
          && (lastAhead === undefined || Math.abs(lastAhead - target) >= 16));
      const current = cues[lastStartedIndex(cues, position)];
      const currentUncertain = !current || current.estimated || position - current.end > 2;
      if (tryLive && currentUncertain) {
        tryLive = false;
        nextLiveCheck = position + 32;
        refine.onclick("automatic");
      } else if (center !== undefined) {
        lastAhead = center;
        nextLiveCheck = position + 16;
        refine.onclick(center);
      } else {
        nextLiveCheck = position + 8;
      }
    }
    frame = requestAnimationFrame(tick);
  }
  const onPlay = () => {
    if ($('linked-preparation')) $('linked-preparation').hidden = true;
    clearCorrection();
    if (frame === undefined) frame = requestAnimationFrame(tick);
  };
  audioElement.addEventListener('play', onPlay);
  audioElement.addEventListener('pause', sync);
  if (!audioElement.paused) onPlay();
  audioElement.addEventListener('seeking', onSeeking);
  audioElement.addEventListener('seeked', sync);
  state.syncLinkedPage = sync;
  const release = state.dispose;
  state.dispose = () => {
    timingWork.abort();
    clearHighlight();
    clearConfidence();
    if (frame !== undefined) cancelAnimationFrame(frame);
    audioElement.removeEventListener('play', onPlay);
    audioElement.removeEventListener('pause', sync);
    audioElement.removeEventListener('seeking', onSeeking);
    audioElement.removeEventListener('seeked', sync);
    release?.();
  };
  sync();
}

function updatePageNav(state) {
  const { book, count } = state;
  const page = displayIndex(state);
  if (state.displayPages && (book.displayPosition?.index !== page || book.displayPosition?.count !== count)) {
    book.displayPosition = { index: page, count };
    persist(book);
  }
  const { rtl } = state;
  $('jump-page').value = page + 1;
  $('jump-page').max = count;
  $('jump-page-total').textContent = ' / ' + count;
  $('page-position').textContent = `${page + 1} / ${count}`;
  $('page-position').setAttribute('aria-label', `Go to page. Page ${page + 1} of ${count}`);
  $('pages-left').textContent = (count - page - 1) + ' left';
  const atEnd = page + ($('reader-body').dataset.layout === 'spread' ? 2 : 1) >= count;
  $('previous-page').disabled = rtl ? atEnd : page === 0;
  $('next-page').disabled = rtl ? page === 0 : atEnd;
  $('bookmark').setAttribute('aria-pressed', String(bookmarksOn(state, page).length > 0));
  const progress = $('reader-progress');
  const remaining = count - page - 1;
  progress.style.setProperty('--reading-fraction', (100 * (page + 1) / count) + '%');
  progress.setAttribute('aria-valuenow', page + 1);
  progress.setAttribute('aria-valuemax', count);
  progress.setAttribute('aria-valuetext', `Page ${page + 1} of ${count}, ${remaining} ${remaining === 1 ? 'page' : 'pages'} left`);
  const options = Object.keys(book.marks)
    .map(key => [key, displayFor(state, ...bookmarkPosition(key))])
    .sort((first, second) => first[1] - second[1])
    .map(([key, index]) => new Option('Page ' + (index + 1), key));
  $('page-marks').replaceChildren(new Option('Choose page', ''), ...options);
  $('page-marks').disabled = !options.length;
}

async function renderPage(state, match) {
  state.cancelPendingPage?.();
  const ticket = ++state.pageTicket;
  const { book } = state;
  const page = book.page;
  const fragment = state.displayPages?.[state.displayPage];
  const body = $('reader-body');
  const surface = document.createElement('article');
  surface.className = 'surface';

  const content = state.pages?.[page];
  $('edit-page').disabled = content?.text === undefined;
  const appearance = $('appearance-toggle');
  if (appearance) {
    appearance.hidden = content?.text === undefined;
    if (appearance.hidden && !$('reading-appearance').hidden) appearance.click();
  }
  const clean = [];
  const controller = new AbortController();
  const dispose = () => { controller.abort(); clean.splice(0).forEach(release => release()); };
  state.cancelPendingPage = dispose;
  try {
    if (state.pdf) {
      const pdfPage = await state.pdf.getPage(page + 1);
      if (active !== state || ticket !== state.pageTicket) return;
      const viewport = pdfPage.getViewport({ scale: Math.min(2, 2000 / pdfPage.getViewport({ scale: 1 }).width) });
      surface.style.setProperty('--aspect', viewport.width / viewport.height);
      const canvas = document.createElement('canvas');
      canvas.width = Math.round(viewport.width);
      canvas.height = Math.round(viewport.height);
      surface.classList.add('facsimile');
      surface.append(canvas);
      const task = pdfPage.render({ canvasContext: canvas.getContext('2d'), viewport });
      clean.push(() => task.cancel());
      await task.promise;
      if (active !== state || ticket !== state.pageTicket) return;
      if (state.linkedAudio) await addPdfWordLayer(surface, pdfPage, page, viewport, canvas, controller.signal);
    } else if (content.image || content.loadImage) {
      const blob = content.image || await content.loadImage();
      if (active !== state || ticket !== state.pageTicket) return;
      if (!blob) throw new Error('Comic page is missing.');
      const image = new Image();
      image.alt = content.alt || 'Page ' + (page + 1);
      image.src = URL.createObjectURL(blob);
      clean.push(() => URL.revokeObjectURL(image.src));
      surface.classList.add('facsimile');
      surface.append(image);
      await image.decode();
      if (active !== state || ticket !== state.pageTicket) return;
      surface.style.setProperty('--aspect', image.naturalWidth / image.naturalHeight);
    } else {
      const text = document.createElement('div');
      text.className = 'page-text';
      const value = sectionText(state, page);
      renderText(text, value, sectionStyles(state, page), fragment?.start, fragment?.end);
      if (fragment) {
        surface.classList.add('reflow-page');
        surface.style.height = state.pageHeight + 'px';
      }
      surface.append(text);
      const clearMatch = match && revealBookMatch(fragment ? null : body, text, {
        start: match.start - (fragment?.start ?? 0),
        end: Math.min(fragment?.end ?? value.length, match.end) - (fragment?.start ?? 0),
      });
      if (clearMatch) clean.push(clearMatch);
    }
    let spread;
    if (body.dataset.layout === 'spread' && displayIndex(state) + 1 < state.count) {
      spread = document.createElement('article');
      spread.className = 'surface spread-preview';
      await previewPage(state, displayIndex(state) + 1, spread, controller.signal);
    }
    if (active !== state || ticket !== state.pageTicket) return;
    pageCleanup();
    pageCleanup = dispose;
    state.cancelPendingPage = undefined;
    body.replaceChildren(...(spread ? [surface, spread] : [surface]));
    body.scrollTop = 0;
    updatePageNav(state);
    const canvas = document.createElement('canvas');
    canvas.className = 'ink';
    canvas.setAttribute('aria-label', 'Page annotation canvas');
    surface.append(canvas);
    const text = surface.querySelector('.page-text');
    const ink = attachInk(canvas, book, page, () => ({ ...state, stylus: settings.stylus }), () => persist(book), text, text && fragment);
    clean.push(ink.disconnect);
    $('undo-ink').onclick = ink.undo;
    queueMicrotask(() => { if (active === state) state.syncLinkedPage?.(); });
  } catch (error) {
    if (active !== state || ticket !== state.pageTicket) return;
    dispose();
    state.cancelPendingPage = undefined;
    if (!body.querySelector('.surface')) body.textContent = error.message;
    report(error);
  }
}

let editAction;
function editText(value, save) {
  editAction = save;
  $('edit-value').value = value;
  $('edit').showModal();
}
$('edit-form').onsubmit = event => {
  event.preventDefault();
  editAction($('edit-value').value);
  $('edit').close();
};

const audioElement = $('audio');
let pendingSeek;
function seekPendingAudio() {
  if (!pendingSeek || pendingSeek.book !== playback?.book) return;
  audioElement.currentTime = pendingSeek.time;
  pendingSeek = undefined;
}
let playback;
let audioSaveTime = 0;
let syncReaderPlayback;
const playbackState = () => !playback ? 'stopped' : audioElement.paused ? 'paused' : 'playing';

function refreshDock() {
  const readingBook = books.find(book => book.id === localStorage.lastReading);
  const selected = playback?.book || active?.book
    || readingBook
    || books.find(book => book.id === localStorage.lastBook);
  $('listening-reading').hidden = !readingBook || !playback || Boolean(active?.linkedAudio);
  if (readingBook && playback) {
    $('reading-shortcut-title').textContent = readingBook.title;
    $('reading-shortcut').onclick = () => openBook(readingBook).catch(report);
  }
  const currentPlayer = Boolean(playback && (active?.book === playback.book || active?.linkedAudio === playback.book));
  const showPlayback = Boolean(playback && !currentPlayer);
  const showBook = Boolean(selected && (!active || showPlayback));
  $('session-open').hidden = !showBook;
  $('session-play').hidden = $('session-stop').hidden = !showPlayback;
  if (!showBook) return;
  const symbol = showPlayback ? 'audio' : 'book';
  if ($('session-symbol').dataset.kind !== symbol) {
    $('session-symbol').dataset.kind = symbol;
    $('session-symbol').innerHTML = icon(symbol);
  }
  $('session-title').textContent = selected.title;
  $('session-detail').textContent = showPlayback
    ? `${audioElement.paused ? 'Paused' : 'Listening'} · ${clock(audioElement.currentTime)}`
    : selected.kind === 'audio' ? 'Resume listening' : `Continue reading · Page ${selected.page + 1}`;
  $('session-open').setAttribute('aria-label', 'Open ' + selected.title);
  $('session-open').onclick = () => openBook(selected).catch(report);
  const playLabel = audioElement.paused ? 'Play' : 'Pause';
  if ($('session-play').getAttribute('aria-label') !== playLabel) {
    $('session-play').innerHTML = icon(playLabel.toLowerCase());
    $('session-play').setAttribute('aria-label', playLabel);
  }
}
function installLinkedTransport(state, book) {
  const panel = document.createElement('section');
  panel.className = 'linked-reader-transport';
  panel.setAttribute('aria-label', 'Audiobook playback');
  panel.innerHTML = `<div class="linked-reader-actions">
    ${iconButton('linked-skip-back', 'undo', 'Back 15 seconds')}
    ${iconButton('linked-play-toggle', 'play', 'Play audiobook')}
    ${iconButton('linked-skip-next', 'undo', 'Forward 15 seconds')}
    <output id="linked-reader-time"></output>
    ${iconButton('linked-reader-options', 'more', 'Audiobook link and timing')}
  </div><input id="linked-reader-seek" type="range" min="0" max="0" step=".1" value="0" aria-label="Audiobook position"><p id="linked-preparation" role="status" hidden></p>`;
  $('reader-top-overlay').querySelector('.reader-head').after(panel);
  const play = $('linked-play-toggle');
  const seek = $('linked-reader-seek');
  play.onclick = () => {
    if (audioElement.paused && state.prepareLinkedPlayback) state.prepareLinkedPlayback().catch(report);
    else window.playbackCommand('toggle');
  };
  $('linked-skip-back').onclick = () => window.playbackCommand('back');
  $('linked-skip-next').onclick = () => window.playbackCommand('forward');
  $('linked-reader-options').onclick = () => openLinkEditor(book);
  let seekGestureAt = -Infinity;
  seek.addEventListener('pointerdown', () => { seekGestureAt = performance.now(); });
  seek.addEventListener('keydown', () => { seekGestureAt = performance.now(); });
  seek.oninput = event => {
    if (playback?.book !== book) return;
    if (event.isTrusted && (seekGestureAt <= (state.wordSeekAt ?? -Infinity)
      || (performance.now() - seekGestureAt > 15000))) {
      seek.value = audioElement.currentTime;
      return;
    }
    audioElement.currentTime = Number(seek.value);
  };
  const sync = () => {
    const available = playback?.book === book;
    play.disabled = seek.disabled = !available;
    const label = audioElement.paused ? 'Play' : 'Pause';
    if (play.dataset.status !== label) {
      play.dataset.status = label;
      play.setAttribute('aria-label', label + ' audiobook');
      play.innerHTML = icon(label.toLowerCase());
    }
    seek.max = available && Number.isFinite(audioElement.duration) ? audioElement.duration : 0;
    seek.value = available ? audioElement.currentTime : 0;
    $('linked-reader-time').textContent = clock(Number(seek.value)) + (Number(seek.max) ? " / " + clock(Number(seek.max)) : "");
  };
  syncReaderPlayback = sync;
  const release = state.dispose;
  state.dispose = () => { if (syncReaderPlayback === sync) syncReaderPlayback = undefined; release?.(); };
  sync();
}

function reportPlayback() {
  const duration = Number.isFinite(audioElement.duration) ? audioElement.duration : 0;
  window.AndroidPlayback?.updatePlayback(playbackState(), playback?.book.title || '',
    Math.round(audioElement.currentTime * 1000) || 0, Math.round(duration * 1000));
}
function saveAudio() {
  if (!playback || !audioElement.readyState) return;
  playback.book.time = audioElement.currentTime;
  persist(playback.book);
}
function audioSource(book) {
  return folderDocumentUrl(book.folderFile) + '&media=1';
}

function preparePlayback(book, blob) {
  if (playback?.book === book) return;
  if (playback) stopPlayback();
  playback = { book, url: typeof blob === 'string' ? blob : URL.createObjectURL(blob) };
  audioElement.src = playback.url;
}
function stopPlayback({ savePosition = true } = {}) {
  if (savePosition) saveAudio();
  const old = playback;
  playback = undefined;
  audioElement.pause();
  audioElement.removeAttribute('src');
  audioElement.load();
  if (old?.url.startsWith('blob:')) URL.revokeObjectURL(old.url);
  reportPlayback();
  refreshDock();
}
window.playbackCommand = (command, millis) => {
  if (!playback) return;
  if (command === 'toggle') command = audioElement.paused ? 'play' : 'pause';
  if (command === 'play') audioElement.play().catch(report);
  if (command === 'pause') audioElement.pause();
  if (command === 'stop') {
    if (active?.book === playback.book) {
      audioElement.pause();
      closeReader();
    }
    stopPlayback();
  }
  if (command === 'seek' && Number.isFinite(millis)) audioElement.currentTime = millis / 1000;
  if (command === 'back' || command === 'forward') {
    audioElement.currentTime = Math.max(0, Math.min(audioElement.duration || 0,
      audioElement.currentTime + (command === 'back' ? -15 : 15)));
  }
};
$('session-play').onclick = () => window.playbackCommand('toggle');
$('session-stop').onclick = () => window.playbackCommand('stop');
audioElement.addEventListener('loadedmetadata', () => {
  if (playback?.book.time && playback.book.time < audioElement.duration) audioElement.currentTime = playback.book.time;
  seekPendingAudio();
  syncReaderPlayback?.();
  refreshDock();
});
for (const event of ['play', 'pause', 'ended', 'seeked']) {
  audioElement.addEventListener(event, () => {
    if (event !== 'play') saveAudio();
    reportPlayback();
    syncReaderPlayback?.();
    refreshDock();
  });
}
audioElement.addEventListener('timeupdate', () => {
  if (!playback) return;
  playback.book.time = audioElement.currentTime;
  if (Date.now() - audioSaveTime > 2500) {
    audioSaveTime = Date.now();
    saveAudio();
  }
  refreshDock();
  syncReaderPlayback?.();
  if (active?.audio === audioElement && active.book === playback.book) {
    $('reader-progress').firstElementChild.style.width = (audioElement.duration ? 100 * audioElement.currentTime / audioElement.duration : 0) + '%';
    markTranscript(active);
  }
});
audioElement.addEventListener('error', () => { if (playback) notice('This device could not decode the audio file.', true); });

function updateAudioProgress(book, percent, backend) {
  audioProgress.set(book.id, { percent, backend });
  if (active?.book !== book || !$('audio-status')) return;
  $('audio-status').hidden = false;
  $('transcription-meter').value = percent;
  $('transcription-percent').textContent = percent + '%';
  $('transcription-backend').textContent = backend || 'Processing';
}

function setupAudio(state, blob) {
  const { book } = state;
  state.followLinked = Boolean(linkedEbook(book) && book.ebookLink.passages?.length);
  $('reader-body').innerHTML = `<div id="audio-art" class="album-art"></div>
    <aside id="audio-status" class="transcription-card" hidden>
      <div><strong>Transcribing</strong><output id="transcription-percent">0%</output></div>
      <progress id="transcription-meter" max="100" value="0" aria-label="Transcription progress"></progress>
      <span id="transcription-backend">Preparing</span>
    </aside>
    <div id="transcript" class="transcript" hidden></div>
    <section id="linked-audio-reader" aria-label="Linked ebook" hidden>
      <div class="linked-audio-heading"><div><small>Linked ebook</small><h2 id="linked-audio-title"></h2></div>
        <button id="linked-audio-open" type="button">Open ebook</button>
      </div>
      <article class="linked-audio-page">
        <small id="linked-audio-position"></small>
        <p id="linked-audio-text"></p>
      </article>
      <div class="linked-audio-navigation">
        <button id="linked-audio-previous" type="button">Previous passage</button>
        <button id="linked-audio-next" type="button">Next passage</button>
      </div>
    </section>`;
  $('audio-art').append(cover(book));
  const coverImage = $('audio-art').querySelector('img');
  const footer = document.createElement('footer');
  footer.className = 'reader-tools audio-tools music-controls';
  footer.innerHTML = `<div class="audio-actions">
    <select id="audio-marks" aria-label="Jump to audio bookmark"><option value="">Bookmarks</option></select>
    <button id="import-alignment" type="button">Import timing JSON</button>
    <button id="audio-link-settings" type="button" aria-haspopup="dialog" aria-controls="link-ebook">Link ebook</button>
    <button id="audio-follow-link" type="button" hidden>Follow ebook</button>
    <button id="transcribe" type="button" class="primary">Transcribe</button></div>
    <div class="audio-transport">
    <div class="seek-control"><output id="audio-current">00:00</output>
      <input id="audio-seek" type="range" min="0" max="0" step=".1" value="0" aria-label="Playback position">
      <output id="audio-end">00:00</output></div>
    <div class="playback-row">
      <button type="button" id="audio-back" aria-label="Back 15 seconds">${icon('undo')}<span>15s</span></button>
      <button type="button" id="audio-toggle" class="primary" aria-label="Play">${icon('play')}</button>
      <button type="button" id="audio-next" aria-label="Forward 15 seconds"><span>15s</span>${icon('undo')}</button>
    </div></div>`;
  $('reader').append(footer);
  const audio = state.audio = audioElement;
  const readingArea = $('reader-body');
  const holdLinkedScroll = () => { state.linkedManualScrollUntil = performance.now() + 2400; };
  readingArea.addEventListener('wheel', holdLinkedScroll, { passive: true });
  readingArea.addEventListener('touchmove', holdLinkedScroll, { passive: true });
  preparePlayback(book, blob);
  state.dispose = () => {
    stopLinkedFollow(state);
    readingArea.removeEventListener('wheel', holdLinkedScroll);
    readingArea.removeEventListener('touchmove', holdLinkedScroll);
    saveAudio();
    syncReaderPlayback = undefined;
    if (coverImage) URL.revokeObjectURL(coverImage.src);
  };
  const scrubber = $('audio-seek');
  const play = $('audio-toggle');
  play.onclick = () => audio.paused ? audio.play().catch(report) : audio.pause();
  function syncPlayback() {
    if (active !== state) return;
    const label = audio.paused ? 'Play' : 'Pause';
    if (play.getAttribute('aria-label') !== label) {
      play.innerHTML = icon(label.toLowerCase());
      play.setAttribute('aria-label', label);
    }
    scrubber.max = Number.isFinite(audio.duration) ? audio.duration : 0;
    scrubber.value = audio.currentTime || 0;
    $('audio-current').textContent = clock(audio.currentTime);
    $('audio-end').textContent = clock(audio.duration);
    if (state.followLinked && !$('linked-audio-reader').hidden) updateLinkedPassage(state);
  }
  syncReaderPlayback = syncPlayback;
  scrubber.oninput = () => { audio.currentTime = Number(scrubber.value); };
  syncPlayback();
  refreshDock();
  $('audio-back').onclick = () => { audio.currentTime = Math.max(0, audio.currentTime - 15); };
  $('audio-next').onclick = () => { audio.currentTime = Math.min(audio.duration || audio.currentTime, audio.currentTime + 15); };
  $('audio-marks').onchange = event => {
    if (event.target.value) audio.currentTime = Number(event.target.value);
    event.target.value = '';
  };
  function audioMarks() {
    $('audio-marks').replaceChildren(new Option('Bookmarks', ''), ...Object.keys(book.marks)
      .map(time => new Option(clock(Number(time)), time)));
  }
  audioMarks();
  $('bookmark').onclick = () => {
    book.marks[Math.floor(audio.currentTime)] = true;
    audioMarks();
    persist(book);
    notice('Bookmarked at ' + clock(audio.currentTime) + '.');
  };
  $('import-alignment').onclick = () => $('alignment').click();
  $('audio-link-settings').onclick = () => openLinkEditor(book);
  $('audio-follow-link').onclick = () => {
    state.followLinked = !state.followLinked;
    renderTranscript(state);
  };
  $('linked-audio-open').onclick = () => {
    const ebook = linkedEbook(book);
    if (ebook) openBook(book).catch(report);
  };
  $('transcribe').disabled = $('import-alignment').disabled = jobs.has(book.id);
  $('transcribe').onclick = async () => {
    if (book.transcript?.length && !await confirmTranscriptReplacement()) return;
    if (active !== state || jobs.has(book.id)) return;
    state.followLinked = false;
    enqueue(book);
    renderTranscript(state);
  };
  const processing = audioProgress.get(book.id);
  if (processing) updateAudioProgress(book, processing.percent, processing.backend);
  renderTranscript(state);
}

function renderTranscript(state) {
  const ebook = linkedEbook(state.book);
  const showFollow = Boolean(ebook && state.book.ebookLink.passages?.length);
  const following = showFollow && state.followLinked;
  $('audio-link-settings').textContent = ebook ? 'Linked ebook' : 'Link ebook';
  $('audio-follow-link').hidden = !showFollow;
  $('audio-follow-link').textContent = following && state.book.transcript?.length
    ? 'Show transcript' : following ? 'Show cover' : 'Follow ebook';
  $('linked-audio-reader').hidden = !following;
  if (following) {
    $('audio-art').hidden = $('transcript').hidden = true;
    $('linked-audio-title').textContent = ebook.title;
    state.linkedPassage = undefined;
    updateLinkedPassage(state);
    return;
  }
  stopLinkedFollow(state);
  const preview = previews.get(state.book.id);
  const hasTranscript = Boolean(preview || state.book.transcript?.length || jobs.has(state.book.id));
  $('audio-art').hidden = hasTranscript;
  $('transcript').hidden = !hasTranscript;
  if (preview) {
    const target = $('transcript');
    if (!target.classList.contains('transcript-preview')) {
      target.replaceChildren();
      target.classList.add('transcript-preview');
      state.previewCount = 0;
    }
    for (const text of preview.slice(state.previewCount)) {
      const line = document.createElement('p');
      line.textContent = text;
      target.append(line);
    }
    state.previewCount = preview.length;
    return;
  }
  $('transcript').classList.remove('transcript-preview');
  const root = $('transcript');
  const segments = state.book.transcript || [];
  const { audio, book } = state;
  root.replaceChildren();
  if (!segments.length) {
    root.textContent = 'Play the audiobook, transcribe it, or import timing JSON to follow along.';
    return;
  }
  state.highlight = -1;
  state.wordHighlight = -1;
  state.segments = [];
  for (const [index, segment] of segments.entries()) {
    const row = document.createElement('div');
    row.className = 'segment';
    const time = document.createElement('button');
    time.className = 'timestamp';
    time.textContent = clock(segment.start);
    time.onclick = () => { audio.currentTime = segment.start; };
    const text = document.createElement('p');
    const words = [];
    const editKey = 'segment-' + index;
    if (book.edits[editKey] !== undefined || !segment.words.length) {
      text.textContent = book.edits[editKey] ?? segment.text;
    } else {
      const contents = document.createDocumentFragment();
      for (const word of segment.words) {
        const token = document.createElement('button');
        token.className = 'word';
        token.textContent = word.text;
        token.onclick = () => { audio.currentTime = word.start; };
        words.push(token);
        contents.append(token, ' ');
      }
      text.append(contents);
    }
    const edit = document.createElement('button');
    edit.textContent = 'Edit';
    edit.setAttribute('aria-label', 'Edit text at ' + time.textContent);
    edit.onclick = () => editText(book.edits[editKey] ?? segment.text, value => {
      book.edits[editKey] = value;
      persist(book);
      renderTranscript(state);
    });
    row.append(time, text, edit);
    root.append(row);
    state.segments.push({ row, words });
  }
  markTranscript(state);
}

function lastStartedIndex(items, time, startOf = item => item.start) {
  let start = 0;
  let end = items.length;
  while (start < end) {
    const mid = Math.floor((start + end) / 2);
    if (startOf(items[mid]) <= time) start = mid + 1;
    else end = mid;
  }
  return start - 1;
}

function timedIndex(items, time) {
  const index = lastStartedIndex(items, time);
  return index >= 0 && time < items[index].end ? index : -1;
}

function stopLinkedFollow(state) {
  if (state.linkedFrame === undefined) return;
  cancelAnimationFrame(state.linkedFrame);
  state.linkedFrame = undefined;
}

function renderLinkedWords(state, passage) {
  const root = $('linked-audio-text');
  const text = passage.text;
  const fragment = document.createDocumentFragment();
  const timings = timedPassageWords(passage);
  const buttons = [];
  let cursor = 0;
  for (const [index, word] of timings.entries()) {
    fragment.append(text.slice(cursor, word.offset));
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'linked-audio-word';
    button.tabIndex = index === 0 ? 0 : -1;
    button.textContent = text.slice(word.offset, word.endOffset);
    button.onclick = () => { state.audio.currentTime = word.start; };
    buttons.push(button);
    fragment.append(button);
    cursor = word.endOffset;
  }
  fragment.append(text.slice(cursor));
  root.replaceChildren(fragment);
  root.onkeydown = event => {
    if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
    const current = buttons.indexOf(event.target);
    const next = buttons[current + (event.key === 'ArrowRight' ? 1 : -1)];
    if (!next || current < 0) return;
    event.preventDefault();
    buttons[current].tabIndex = -1;
    next.tabIndex = 0;
    next.focus();
  };
  state.linkedWords = { timings, buttons };
  state.linkedWord = undefined;
  state.linkedLine = undefined;
}

function followLinkedWord(state, word) {
  if (state.audio.paused || performance.now() < (state.linkedManualScrollUntil || 0)
    || state.linkedLine === word.offsetTop) return;
  state.linkedLine = word.offsetTop;
  const body = $('reader-body');
  const viewport = body.getBoundingClientRect();
  const bounds = word.getBoundingClientRect();
  if (bounds.top >= viewport.top + .14 * viewport.height && bounds.bottom <= viewport.bottom - .16 * viewport.height) return;
  body.scrollBy({
    top: (bounds.top + bounds.bottom) / 2 - (viewport.top + .46 * viewport.height),
    behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth',
  });
}

function updateLinkedPassage(state) {
  const passages = state.book.ebookLink?.passages;
  if (!passages?.length) return;
  if (state.audio.paused) stopLinkedFollow(state);
  else if (state.linkedFrame === undefined) {
    state.linkedFrame = requestAnimationFrame(() => {
      state.linkedFrame = undefined;
      if (active === state && state.followLinked && !$('linked-audio-reader').hidden) updateLinkedPassage(state);
    });
  }
  const time = state.audio.currentTime;
  const index = lastStartedIndex(passages, time);
  const matched = index >= 0 && time < passages[index].end;
  const display = Math.max(0, index);
  if (state.linkedPassage !== display) {
    state.linkedPassage = display;
    renderLinkedWords(state, passages[display]);
  }
  const { timings, buttons } = state.linkedWords;
  const selected = matched ? timedIndex(timings, time) : -1;
  if (state.linkedWord !== selected) {
    buttons[state.linkedWord]?.classList.remove('current');
    const word = buttons[selected];
    word?.classList.add('current');
    state.linkedWord = selected;
    if (word) followLinkedWord(state, word);
  }

  if (state.linkedStatusPassage !== index || state.linkedStatusMatched !== matched || state.linkedStatusWord !== selected) {
    state.linkedStatusPassage = index;
    state.linkedStatusMatched = matched;
    state.linkedStatusWord = selected;
    const status = !matched ? 'Timing unavailable here · Showing nearby ebook text'
      : selected < 0 ? (passages[display].estimated ? 'Estimated passage' : 'Matched passage')
      : timings[selected].estimated ? 'Estimated word timing' : 'Matched word timing';
    $('linked-audio-position').textContent = matched ? `${clock(passages[display].start)} · ${status}` : status;
    const previous = matched ? index - 1 : index;
    for (const [id, target] of [['linked-audio-previous', passages[previous]], ['linked-audio-next', passages[index + 1]]]) {
      const button = $(id);
      button.disabled = !target;
      button.onclick = target ? () => { state.audio.currentTime = target.start; } : null;
    }
  }
}

function markTranscript(state) {
  if (state.followLinked && !$('linked-audio-reader').hidden) {
    updateLinkedPassage(state);
    return;
  }
  if (!state.book.transcript?.length || !state.segments?.length) return;
  const { audio, book, segments } = state;
  const next = timedIndex(book.transcript, audio.currentTime);
  if (next !== state.highlight) {
    segments[state.highlight]?.row.classList.remove('current');
    segments[state.highlight]?.words[state.wordHighlight]?.classList.remove('current-word');
    state.highlight = next;
    state.wordHighlight = -1;
    if (next >= 0) {
      segments[next].row.classList.add('current');
      if (!audio.paused) segments[next].row.scrollIntoView({ block: 'nearest' });
    }
  }
  if (next < 0 || !segments[next].words.length) return;
  const word = timedIndex(book.transcript[next].words, audio.currentTime);
  if (word !== state.wordHighlight) {
    segments[next].words[state.wordHighlight]?.classList.remove('current-word');
    segments[next].words[word]?.classList.add('current-word');
    state.wordHighlight = word;
  }
}

let timingImportBook;
$('linked-import-timing').onclick = () => {
  timingImportBook = linkingBook;
  $('alignment').click();
};
$('alignment').addEventListener('cancel', () => { timingImportBook = undefined; });
$('linked-transcribe').onclick = async () => {
  const book = linkingBook;
  if (!book || jobs.has(book.id)) return;
  if (book.transcript?.length && !await confirmTranscriptReplacement()) return;
  enqueue(book);
  if ($('link-ebook').open) updateLinkEditor();
};
async function importCtcTiming(book, timing, ebookSource, quiet = false) {
  const ebook = linkedEbook(book);
  const previous = book.ebookLink;
  const { reference, cues } = timing;
  if (!ebook || typeof reference !== 'string' || !reference.trim() || reference.length > 20000 ||
      !Array.isArray(cues) || cues.length < 5 || cues.length > 2000)
    throw new Error('CTC timing requires a linked ebook and an aligned excerpt.');
  const text = ebookSource ?? await ebookText(ebook);
  const offset = text.indexOf(reference);
  if (offset < 0 || text.indexOf(reference, offset + 1) >= 0)
    throw new Error('The timing excerpt must appear exactly once in the linked ebook.');
  let lastOffset = 0;
  let lastTime = 0;
  const verified = cues.map(cue => {
    if (!Number.isInteger(cue.offset) || !Number.isInteger(cue.endOffset)
      || cue.offset < lastOffset || cue.endOffset <= cue.offset || cue.endOffset > reference.length
      || !Number.isFinite(cue.start) || !Number.isFinite(cue.end)
      || cue.start < lastTime || cue.end <= cue.start || !Number.isFinite(cue.confidence) || cue.confidence < .42 || cue.confidence > 1)
      throw new Error('The CTC timings must be ordered and include valid word confidence.');
    const word = reference.slice(cue.offset, cue.endOffset).normalize('NFKC').toLowerCase();
    if (!/^[\p{L}\p{N}]+(?:['’-][\p{L}\p{N}]+)*$/u.test(word))
      throw new Error('A CTC cue must identify an ebook word.');
    lastOffset = cue.endOffset;
    lastTime = cue.end;
    return { ...cue, word, offset: offset + cue.offset, endOffset: offset + cue.endOffset };
  });
  if (book.ebookLink !== previous || !books.includes(book)) throw new Error('The ebook link changed during import.');
  const revision = { ...previous, repairWindows: [
    ...(previous.repairWindows ?? []), { cues: verified, ctc: true, refined: true },
  ] };
  book.ebookLink = revision;
  try { await saveBook(book); }
  catch (error) { if (book.ebookLink === revision) book.ebookLink = previous; throw error; }
  active?.syncLinkedPage?.();
  if (!quiet) notice('CTC word timings imported.', false, 3000);
}

$('alignment').onchange = async event => {
  const file = event.target.files[0];
  const book = timingImportBook || (active?.book.kind === 'audio' ? active.book : null);
  timingImportBook = undefined;
  event.target.value = '';
  if (!file || !book || jobs.has(book.id)) return;
  try {
    const payload = JSON.parse(await file.text());
    if (payload?.format === 'alessandria-ctc-v1') {
      await importCtcTiming(book, payload);
      return;
    }
    const transcript = normalizeTranscript(payload);
    if (!transcript.length) throw new Error('The file has no valid timestamps.');
    if (book.transcript?.length && !await confirmTranscriptReplacement()) return;
    if (!books.includes(book) || jobs.has(book.id)) return;
    book.transcript = transcript;
    book.edits = {};
    await saveBook(book);
    if (active?.book === book) renderTranscript(active);
    if ($('link-ebook').open && linkingBook === book) updateLinkEditor();
    notice('Timing imported.');
  } catch (error) { report(error); }
};

allBooks().then(items => {
  books = items;
  renderLibrary();
  const continuing = books.find(book => book.pendingTranscription === 'device' && window.AndroidWhisper?.hasWork(book.id));
  if (continuing) enqueue(continuing, 'device');
  for (const book of books) {
    if (book.folderFile) queueFolderCover(book);
    else measureBook(book);
    if (book !== continuing && book.pendingTranscription === settings.engine) enqueue(book, settings.engine);
  }
  if (native) {
    window.readFolderSelection = readFolderSelection;
    if (!readFolderSelection() && localStorage.pendingFolder) scanFolder(JSON.parse(localStorage.pendingFolder));
  }
  refreshMeasuredShelf();
  refreshDock();
  const last = books.find(book => book.id === localStorage.lastBook);
  if (settings.resume && last) openBook(last);
}).catch(report);


import { publicationMetadata, supportsPublicationMetadata } from './catalog-metadata.js';
import '@m3e/web/loading-indicator';
import '@m3e/web/shape';
import '@m3e/web/badge';
import '@m3e/web/button';
import '@m3e/web/icon-button';
import '@m3e/web/button-group';
import '@m3e/web/progress-indicator';
import '@material/web/button/filled-button.js';
import '@material/web/button/filled-tonal-button.js';
import '@material/web/button/text-button.js';
import '@material/web/fab/fab.js';
import '@material/web/list/list.js';
import '@material/web/list/list-item.js';
import '@material/web/chips/chip-set.js';
import '@material/web/chips/filter-chip.js';
import '@material/web/textfield/outlined-text-field.js';
import '@material/web/select/filled-select.js';
import '@material/web/select/select-option.js';
import '@material/web/iconbutton/icon-button.js';
import '@material/web/iconbutton/filled-icon-button.js';
import '@material/web/slider/slider.js';
import '@material/web/ripple/ripple.js';
import '@material/web/switch/switch.js';
import '@material/web/progress/linear-progress.js';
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
import { allBooks, openFiles, openComicPage, saveBooks, saveBook, saveAudioPosition, addBook, addFolderBooks, addComic, copyFolderBook, removeBook } from './storage.js';
import { documentExtensions, importFormat, importItems, epubPages, epubCover, plainPages, imageBlob, extension, isCoverFile, isDocumentFile, parentPath, kindOf } from './formats.js';
import { attachInk } from './ink.js';
import { playbackButton, interfaceHtml, formatOptions, sortOptions, icon, iconButton, pageTools, readingAppearance } from './interface.js';
import { transcribeOnDevice, transcribePriorityClip } from './device-transcription.js';
import { progressLabel, transcriptionPercent } from './transcription-progress.js';
import { narrationBuffer } from './audiobook-alignment.js';
import { rebaseEpub } from './epub-anchors.js';
import { narrationProbeCenter, locateDecodedPassage, narrationPauses, shortWordAttack, acousticPassage, sequentialNarrationWords, consistentWithNarration, scoredNarrationVariants, verifiedOmissions, verifyItalianReadings, corroborateAcousticWords, compatibleWordCorrection, exactNarrationRuns, choosePreparationProbe, nextPreparationProbe, tokens as narrationTokens, matchAudiobook, timedPassageWords, alignTimedWords, orderedCues, mergeTimingEvidence, narrationClock, adaptiveSampling, assessAudioSample, createTimedWordAligner, estimateNarrationGap, calibrateWindow, guideNarration, narrationAhead, verifyNarrationWindow } from './audiobook-alignment.js';
import { packShelves, shelfGestures } from './shelf.js';
import { groupLibrary, attachFolderPaging } from './folder-shelves.js';
import { createBookSearch, revealBookMatch, findMatches } from './book-search.js';
import { hasTextSections, savedRanges } from './book-highlights.js';
import { pageAtAnchor, paginateText, renderText } from './text-pagination.js';
import { attachTextPinch } from './text-pinch.js';
import { attachPageTurns } from './page-turn.js';
import { setupAppUpdates } from './app-updates.js';

const $ = id => document.getElementById(id);
const app = $('app');
const native = location.hostname === 'alessandria.local';
const deviceAvailable = Boolean(window.AndroidWhisper);
let deviceHardware;
try { deviceHardware = JSON.parse(window.AndroidWhisper.hardware()); } catch { /* Browser or older native host. */ }
const audioLimitMiB = (deviceHardware?.ramMiB ?? 0) >= 6000 ? 4096 : 2048;
const defaults = { depth: 3, maxAudioMiB: audioLimitMiB, resume: false, automaticUpdates: true, rtl: true, auto: false, endpoint: '', token: '', language: '',
  theme: 'dark', whitePage:false, night:false, stylus: false, sort: 'recent', scaleSpines: true, engine: deviceAvailable ? 'device' : 'server' };
const sortLabels = new Map(sortOptions);
const allFormats = formatOptions.map(([key]) => key);
let settings;
try {
  const old = JSON.parse(localStorage.settings || '{}');
  settings = { ...defaults, formats: allFormats, ...old };
  if (!old.formatListVersion && Array.isArray(old.formats) && old.formats.includes('text')) {
    settings.formats = [...new Set([...old.formats, ...documentExtensions])];
  }
  if (old.formatListVersion === 2) {
    if (old.formats.includes('docx')) settings.formats = [...settings.formats, 'doc'];
    if (old.formats.includes('pptx')) settings.formats = [...settings.formats, 'ppt'];
  }
  settings.formatListVersion = 3;
  delete settings.layout;
  if (!sortLabels.has(settings.sort)) settings.sort = defaults.sort;
  Object.assign(settings, { theme: 'dark', auto: false, scaleSpines: true, engine: 'device', maxAudioMiB: audioLimitMiB });
} catch { settings = { ...defaults, formats: allFormats }; }
let books = [];
let active;
let generation = 0;
let pageCleanup = () => {};
let importBusy = false;
let scanningFolder = false;
let browserRefreshSource;
let shelfUpdate;
let lastShelfScroll = -Infinity;
function showImportedBooks() {
  if (shelfUpdate) return;
  shelfUpdate = setTimeout(() => {
    shelfUpdate = undefined;
    if (active || document.querySelector('dialog[open]')) return;
    const scroller = $('shelf-scroll');
    if (performance.now() - lastShelfScroll < 220 || scroller.matches(':active') || scroller.querySelector('.sweep-current')) {
      showImportedBooks();
      return;
    }
    const top = scroller.scrollTop;
    renderLibrary();
    scroller.scrollTop = top;
  }, 320);
}
const jobs = new Set();
const previews = new Map();
const continuousPreviews = new Map();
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
    if (removedSources.has(book.sourceId ?? sourceParts(book)[0])) return false;
    if (!isImageBook(book)) return true;
    const [source, directory, origin] = sourceParts(book);
    return origin !== 'images' || !editions.has(sourceDirectory(source, directory));
  });
}
const bookIcons = { audio: 'audio', epub: 'book', text: 'book', pdf: 'file', manga: 'manga' };
const colors = ['#865643', '#395a50', '#5d506a', '#59653d', '#335b73', '#8f633c'];
const clock = seconds => {
  const value = Math.floor(Number.isFinite(seconds) ? seconds : 0);
  const minutes = String(Math.floor(value / 60) % 60).padStart(2,'0');
  const remainder = String(value % 60).padStart(2,'0');
  return value >= 3600 ? `${String(Math.floor(value / 3600)).padStart(2,'0')}:${minutes}:${remainder}` : `${minutes}:${remainder}`;
};
let noticeTimer;
const notice = (value = '', error = false, duration = 5000) => {
  if (window.AndroidMaterial) return emitMaterial('notice', {value,error,duration});
  clearTimeout(noticeTimer);
  $('notice').textContent = value;
  $('notice').classList.toggle('error', error);
  if (value && duration) noticeTimer = setTimeout(() => notice(), duration);
};
const report = error => notice(error.message || String(error), true);
const persist = book => saveBook(book).catch(report);
const theme = () => {
  document.documentElement.toggleAttribute('data-white-page',settings.whitePage);
  document.documentElement.toggleAttribute('data-night',settings.night);
  document.documentElement.dataset.theme = settings.theme;
  window.AndroidLibraryWork?.setChromeTheme(settings.theme === 'dark');
};

app.innerHTML = interfaceHtml;
if (window.AndroidMaterial) document.documentElement.dataset.material = '';
// These toggles reflect saved reader or library state, including changes made elsewhere.
app.addEventListener('click', event => {
  if (event.target.closest('md-icon-button[toggle]')) event.preventDefault();
}, true);
document.addEventListener('pointerdown', () => { app.dataset.input = 'pointer'; }, {capture:true, passive:true});
document.addEventListener('keydown', () => { delete app.dataset.input; }, true);

for (const button of app.querySelectorAll('dialog.editorial-dialog [data-close]')) {
  button.classList.add('menu-close');
  button.closest('dialog').append(button);
}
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
  offerNotifications: () => confirmChange('Job notifications', 'Show Android notifications for background jobs?', 'Enable notifications'),
});
const bookSearch = createBookSearch($('book-search'));
window.stopBackgroundOperations = () => {
  activity.stop('folder');
  for (const book of books) if (book.pendingTranscription === 'server') activity.stop(book.id);
};

theme();

let filter = 'all';
let tag = '';
let folderSources = [];
let removedSources = new Set();
try {
  removedSources = new Set(JSON.parse(localStorage.removedFolderSources || '[]'));
  const savedSources = JSON.parse(localStorage.folderSources || '[]');
  if (Array.isArray(savedSources)) folderSources = savedSources;
} catch { /* No saved folders. */ }
let browseField = '';
let selectedFolder = localStorage.shelfFolder ?? '';
let shelfFolders = [];
let shownFolder;
let detailsBook;
const preparedShelves = new Map();
const shelfRows = new Map();
const listToggle = $('shelf-list-toggle');
listToggle.selected = localStorage.shelfList === 'true';
listToggle.onclick = () => {
  localStorage.shelfList = String(localStorage.shelfList !== 'true');
  listToggle.selected = localStorage.shelfList === 'true';
  renderLibrary();
};
$('shelf-scroll').addEventListener('scroll', () => { lastShelfScroll = performance.now(); }, {passive:true});
const shelfPlacements = new WeakMap();
const placementStarts = new Map();
const shelfEntrance = new IntersectionObserver(records => {
  for (const {target,isIntersecting} of records) {

    const rowBooks = target.querySelectorAll('.book');

    if (!isIntersecting || document.hidden) continue;
    let order = 0;
    for (const book of rowBooks) {
      const id = book.dataset.bookId;
      if (matchMedia('(prefers-reduced-motion: reduce)').matches) { placementStarts.set(id,-Infinity); continue; }
      if (shelfPlacements.has(book)) continue;
      const now = performance.now();
      if (!placementStarts.has(id)) {
        placementStarts.set(id,now + Math.min(order++ * 24, 180));
      }
      const delay = placementStarts.get(id) - now;
      if (delay <= -320) continue;
      const motion = book.querySelector('.book-carriage').animate([
        {transform:'translateZ(calc(var(--cover-width) + 24px))', easing:'cubic-bezier(.22,.52,.3,1)'},
        {transform:'translateZ(0px)', visibility:'visible'},
      ], {duration:320,delay,fill:'backwards'});
      motion.id = 'shelf-placement';
      shelfPlacements.set(book, motion);
      motion.onfinish = () => {
        if (shelfPlacements.get(book) === motion) shelfPlacements.delete(book);
      };
    }
  }
}, {root:$('shelf-scroll')});
function replayVisibleShelves() {
  if (document.hidden || $('library').hidden || document.querySelector('dialog[open]')) return;
  for (const row of shelfRows.keys()) if (row.childElementCount > 1) {

    shelfEntrance.unobserve(row);
    shelfEntrance.observe(row);
  }
}
document.addEventListener('visibilitychange', replayVisibleShelves);
const shelfViewport = new IntersectionObserver(records => {
  for (const { target, isIntersecting } of records) {
    const row = shelfRows.get(target);
    if (!row) continue;
    if (isIntersecting && target.childElementCount === 1) {
      const contents = createShelfRow(row.layout, row.urls);
      target.append(...contents.children);
      shelfEntrance.observe(target);
    } else if (!isIntersecting && !row.pinned && !target.contains(document.activeElement) && !target.querySelector('.book-extracted')) {
      unloadShelfRow(target, row);
    }
  }
}, { root: $('shelf-scroll'), rootMargin: '270px 0px' });
const tagShelf = Symbol('tagShelf');
const cancelFolderSwipe = attachFolderPaging($('shelf-scroll'), moveShelfFolder, () => Boolean(tag));
const clearShelfPreview = shelfGestures($('shelves'), cancelFolderSwipe, shelfPlacements);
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
let measuredShelfChanged = false;
function measureBook(book) {
  if ((book.pageCount && (book.kind !== 'epub' || book.cover || book.coverChecked)) || measured.has(book.id) || book.kind === 'audio') return;
  measured.add(book.id);
  measuring = measuring.then(async () => {
    const storage = await openFiles(book.id);
    if (storage?.pageOrder) {
      if (!book.pageCount && storage.pageOrder.length) {
        book.pageCount = storage.pageOrder.length;
        measuredShelfChanged = true;
      }
      return;
    }
    if (!storage?.files?.length) return;
    const blob = storage.files[0];
    let count = book.pageCount;
    if (book.kind === 'epub' && !book.cover && !book.coverChecked) {
      book.cover = await epubCover(blob).catch(() => undefined);
      if (book.cover) measuredShelfChanged = true;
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
      } else count = book.kind === 'epub' ? await epubPages(blob, true) : (await plainPages(book.filename, blob)).length;
    }
    if (!count || !books.includes(book) || book.pageCount) return;
    book.pageCount = count;
    measuredShelfChanged = true;
    await persist(book);
  }).catch(() => { /* An unreadable or locked book can still be identified when opened. */ });
}
function refreshMeasuredShelf() {
  measuring.then(() => {
    if (!measuredShelfChanged) return;
    measuredShelfChanged = false;
    showImportedBooks();
  });
}
function prunePreparedShelves(keep = []) {
  for (const id of preparedShelves.keys()) {
    if (keep.includes(id)) continue;
    preparedShelves.delete(id);
  }
}
function unloadShelfRow(element, row) {
  shelfEntrance.unobserve(element);
  element.replaceChildren(element.firstElementChild);
  for (const url of row.urls) URL.revokeObjectURL(url);
  row.urls.length = 0;
}
const coverCards = new Map();
const coverViewport = new IntersectionObserver(records => {
  for (const {target,isIntersecting} of records) {
    const card = coverCards.get(target);
    if (!card) continue;
    if (isIntersecting && !target.firstChild) {
      target.append(cover(card.book,card.urls));
    }
    if (!isIntersecting && target.firstChild) clearCoverCard(target,card);
  }
}, {root:$('shelf-scroll'),rootMargin:'240px'});
function clearCoverCard(target,card) {
  target.replaceChildren();
  for (const url of card.urls) URL.revokeObjectURL(url);
  card.urls.length = 0;
}
function showShelfRows(layout) {
  const flat = localStorage.shelfList === 'true';
  const existing=new Map();
  if(!flat) for(const [el,row] of shelfRows) existing.set(row.key,el);
  if(flat || coverCards.size){
    coverViewport.disconnect();
    for(const [el,card] of coverCards) clearCoverCard(el,card);
    coverCards.clear();
  }
  if(flat) for(const [el,row] of shelfRows){shelfViewport.unobserve(el);unloadShelfRow(el,row);shelfRows.delete(el);}
  $('shelves').classList.toggle('book-list-mode', flat);
  if (flat) {
    const list = document.createElement('ul');
    for (const {entries, name} of layout) {
      for (const [index, {book}] of entries.entries()) {
        const item = document.createElement('li');
        if (index === 0 && name) {
          const label = document.createElement('strong');
          label.textContent = name;
          const section = document.createElement('li');
          section.className = 'cover-section';
          section.append(label);
          list.append(section);
        }
        const button = document.createElement('button');
        button.type = 'button';
        button.setAttribute('aria-label',book.title);
        const artwork = document.createElement('span');
        artwork.className = 'cover-card-art';
        artwork.ariaHidden = 'true';
        button.append(artwork);
        coverCards.set(artwork,{book,urls:[]});
        coverViewport.observe(artwork);
        button.onclick = () => showDetails(book);
    button.oncontextmenu = event => { event.preventDefault(); if (event.pointerType === 'mouse' && !$('details').open) showDetails(book); };
        item.append(button);
        list.append(item);
      }
    }
    $('shelf-world').replaceChildren(list);
    return;
  }
  const rows = layout.map(item => {
    const key=JSON.stringify([item.name,...item.entries.map(({book,width,horizontal,lean})=>[book.id,book.title,book.series,book.color,book.cover?.size,width,horizontal,lean])]);
    const previous=existing.get(key);
    if(previous){existing.delete(key);return previous;}
    const element = document.createElement('div');
    element.className = 'shelf';
    const ends = document.createElement('span');
    ends.className = 'shelf-ends';
    ends.ariaHidden = 'true';
    element.append(ends);
    const upright = item.entries.filter(entry => !entry.horizontal);
    const stack = item.entries.filter(entry => entry.horizontal);
    const stackedHeight = stack.reduce((height, entry) => height + entry.width, 0) + Math.max(0, stack.length - 1) * .12;
    const height = Math.max(8, Math.max(stackedHeight, ...upright.map(entry => entry.height)) + .99);
    element.style.setProperty('--shelf-row-height', `${height}rem`);
    shelfRows.set(element, { key, layout: item, urls: [] });
    return element;
  });
  const world=$('shelf-world');
  for(const el of existing.values()){shelfViewport.unobserve(el);unloadShelfRow(el,shelfRows.get(el));shelfRows.delete(el);el.remove();}
  if(world.firstElementChild?.tagName==='UL') world.replaceChildren();
  rows.forEach((row,i)=>{
    const data = shelfRows.get(row);
    data.pinned = i < 4;
    if (data.pinned && row.childElementCount === 1) {
      for (const {book} of data.layout.entries) placementStarts.set(book.id,-Infinity);
      row.append(...createShelfRow(data.layout,data.urls).children);
    }
    if(world.children[i]!==row) world.insertBefore(row,world.children[i]||null);
    shelfViewport.observe(row);
  });
}
function cover(book, coverUrls) {
  const art = document.createElement('span');
  art.className = 'cover';
  art.style.setProperty('--cover', book.color || 'var(--binding, #504158)');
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
const pageTotal = book => book.kind === 'audio' ? 0 : (book.catalogPageCount || book.spinePages || book.pageCount || 0);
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
  if (tag || browseField) return false;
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
  if (window.AndroidMaterial) return scheduleLibrary();
  if (!reuseShelves) prunePreparedShelves();
  const query = $('search').value.trim().toLowerCase();
  const sortLabel = 'Sort library: ' + sortLabels.get(settings.sort);
  $('sort-open').title = sortLabel;
  $('sort-open').setAttribute('aria-label', sortLabel);
  const collection = libraryBooks().filter(book => !choosingLinkFor || ['pdf', 'epub', 'text'].includes(book.kind));
  const allTags = [...new Set([...collection.flatMap(book=>book.tags), ...Array.from(tagIcons.values(), item => item.name)])].sort();
  if (!allTags.includes(tag)) tag = '';
  if (!$('manage').open) {
    renderTagFilters(allTags);
  }
  const matches = collection.filter(book => {
    const includesQuery = [book.title, book.author, book.filename || '', book.series || '', book.publisher || '', ...book.tags].some(value => value.toLowerCase().includes(query));
    const includesFilter = filter === 'all' || (book.kind === filter && !isImageBook(book)) || (filter === 'favorite' && book.favorite)
      || (filter === 'book' && ['pdf', 'text', 'epub'].includes(book.kind)) || (filter === 'recent' && book.opened);
    return includesQuery && includesFilter && (!tag || book.tags.includes(tag));
  }).sort((a, b) => bookOrders[settings.sort](a, b) || byTitle(a, b) || newest(a, b));
  const volumes = new Map();
  for (const [index,book] of matches.entries()) {
    const part = book.series?.trim().match(/^(.+?)\s+(\d+|[IVXLCDM]+)$/i);
    if (!part) continue;
    const roman = {I:1,V:5,X:10,L:50,C:100,D:500,M:1000};
    const letters = [...part[2].toUpperCase()].map(c=>roman[c]);
    const number = Number(part[2]) || letters.reduce((n,v,i)=>n+(v<letters[i+1] ? -v : v),0);
    const key = part[1].toLowerCase();
    if (!volumes.has(key)) volumes.set(key,[]);
    volumes.get(key).push({index,number,book});
  }
  for (const group of volumes.values()) {
    const ordered = [...group].sort((a,b)=>a.number-b.number);
    group.forEach(({index},i)=>{matches[index]=ordered[i].book;});
  }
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
  const pageBooks = query || browseField || tag ? matches : matches.filter(book => sections.some(section => section.books.has(book)));
  const total = query || browseField ? pageBooks.length : tag ? collection.filter(book => book.tags.includes(tag)).length
    : sections.reduce((sum, section) => sum + section.books.size, 0);
  const count = pageBooks.length === total ? String(total) : `${pageBooks.length} of ${total}`;
  const countLabel = `${count} ${total === 1 ? 'title' : 'titles'}`;
  if ($('library-count').textContent !== countLabel) $('library-count').textContent = countLabel;
  const location = $('library-location');
  const locationLabel = (browseField && (browseField==='year'?'Years':'Authors')) || tag || shownFolder.path;
  if (location.textContent !== locationLabel) location.textContent = location.title = locationLabel;
  const locationIcon = $('library-location-icon');
  if (locationIcon.dataset.tag !== String(Boolean(tag))) {
    locationIcon.innerHTML = icon(tag ? 'tag' : 'folder');
    locationIcon.dataset.tag = String(Boolean(tag));
  }
  updateFolderControls();
  if(browseField){ locationIcon.innerHTML=icon(browseField==='year'?'calendar':'person'); locationIcon.dataset.tag='browse'; $('open-shelf-folder').disabled=false; }
  $('folder-shelf-nav').hidden = Boolean(tag || browseField) || shelfFolders.length < 2;
  const folderIndex = shelfFolders.indexOf(shownFolder);
  $('shelf-previous-folder').disabled = folderIndex <= 0;
  $('shelf-next-folder').disabled = folderIndex >= shelfFolders.length - 1;
  const shelves = $('shelves');
  clearShelfPreview();
  const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
  const available = shelves.clientWidth || Math.min(window.innerWidth * .8, 1120);
  const width = Math.max(0, available - 1.5 * rem);
  const packing = (subset, name = '') => packShelves(subset, width, rem)
    .map((entries, index) => ({ entries, name: index === 0 ? name : '' }));
  const packFolders = root => sectionsByRoot.get(root.id).flatMap(section =>
    packing(matches.filter(book => section.books.has(book)), section.name));
  const currentId = query ? 'search' : browseField ? 'group:' + browseField : tag ? tagShelf : shownFolder.id;
  const current = prepareShelf(currentId, () => {
    if (query) return packing(matches);
    if (!browseField) return tag ? packing(pageBooks) : packFolders(shownFolder);
    const sections = new Map();
    const unknown = browseField === 'author' ? 'Unknown author' : 'Unknown year';
    for (const book of pageBooks) {
      const name = String(book[browseField] ?? '').trim() || unknown;
      if (!sections.has(name)) sections.set(name, []);
      sections.get(name).push(book);
    }
    return [...sections].sort(([a], [b]) => Number(a === unknown) - Number(b === unknown) || alphabet.compare(a,b))
      .flatMap(([name, titles]) => packing(titles, name));
  });
  showShelfRows(current.layout);
  const keep = [currentId];
  for (const [id, neighbor] of [
    ['shelf-peek-before', !query && !tag && !browseField && shelfFolders[folderIndex - 1]],
    ['shelf-peek-after', !query && !tag && !browseField && shelfFolders[folderIndex + 1]],
  ]) {
    const peek = $(id);
    peek.hidden = !neighbor;
    peek.replaceChildren();
    if (!neighbor || localStorage.shelfList === 'true') { peek.hidden = true; continue; }
    keep.push(neighbor.id);
    const page = prepareShelf(neighbor.id, () => packFolders(neighbor));
    const rows = page.layout.slice(0, 4).map(({ entries }) => {
      const preview = document.createElement('div');
      preview.className = 'shelf';
      const subset = id === 'shelf-peek-before' ? entries.slice(-2) : entries.slice(0, 2);
      const urls = [];
      const mini = createShelfRow({ entries: subset }, urls);
      const books = mini.querySelectorAll('.book');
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
      for (const url of urls) URL.revokeObjectURL(url);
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
  for (const button of $('filters').querySelectorAll('[data-filter],[data-browse]')) {
    button.selected = browseField ? button.dataset.browse === browseField : button.dataset.filter === filter;
  }
  $('filter-tag').selected = false;
  const chips = $('custom-tag-filters');
  chips.replaceChildren();
  for (const {name,symbol} of tagIcons.values()) {
    const chip = document.createElement('md-icon-button');
    chip.className = 'icon-btn';
    chip.toggle = true;
    chip.selected = tag === name;
    chip.type = 'button';
    chip.innerHTML = icon(tagSymbols.includes(symbol) ? symbol : 'tag');
    chip.title = name;
    chip.setAttribute('aria-label',name);
    chip.setAttribute('aria-pressed', String(tag === name));
    chip.onclick = () => {
      tag = tag === name ? '' : name;
      browseField = '';
      renderLibrary();
    };
    chips.append(chip);
  }
}

function prepareShelf(id, layout) {
  if (!preparedShelves.has(id)) preparedShelves.set(id, { layout: layout() });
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
    const spine = model.querySelector('.inspection-spine');
    for (const corner of ['tl','tr','br','bl']) {
      const point = document.createElement('i');
      point.className = 'spine-corner ' + corner;
      point.ariaHidden = 'true';
      spine.append(point);
    }
    pose.append(model);
    const carriage = document.createElement('span');
    carriage.className = 'book-carriage';
    carriage.append(pose);
    button.append(carriage);
    button.addEventListener('shelfextract', () => button.classList.add('book-extracted'));
    button.onclick = () => showDetails(book);
    button.oncontextmenu = event => { event.preventDefault(); if (event.pointerType === 'mouse' && !$('details').open) showDetails(book); };
    button.addEventListener('shelfopen', event => { if (!$('details').open) { showDetails(book); } });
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

const tagSymbols = ['person','tag', 'star', 'book', 'manga', 'audio', 'bookmark', 'folder', 'recent'];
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
          queueMicrotask(()=>saveDetails(new Event('change')));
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
    paintTag(button, name, name.startsWith('Author · ') ? 'person' : name.startsWith('Year · ') ? 'recent' : tagIcons.get(tagKey(name))?.symbol);
    button.setAttribute('aria-label', 'Edit tag ' + name);
    button.onclick = () => editTag(name);
    root.append(button);
  }
}

function showDetails(book) {
  detailsBook = book;
  $('edit-details').open = true;
  $('detail-error').hidden = true;
  const form = $('details-form');
  Object.assign(form.elements.title, { value: book.title });
  form.elements.author.value = book.author || '';
  form.elements.tags.value = book.tags.join(', ');
  form.elements.tags.setCustomValidity('');
  chosenTagIcons.clear();
  drawDetailTags();
  for (const key of ['year','publisher','editor','edition','series','isbn']) form.elements[key].value = book[key] || '';
  form.elements.catalogPageCount.value = book.catalogPageCount || book.spinePages || '';
  form.elements.catalogPageCount.placeholder = book.pageCount ? String(book.pageCount) : 'Automatic';
  form.elements.favorite.selected = book.favorite;
  $('detail-filename').textContent = $('detail-filename').title = book.filename;
  $('detail-kind').textContent = [bookKind(book),book.series].filter(Boolean).join(' · ');
  $('detail-kind-icon').innerHTML = icon(bookIcons[book.kind]);
  $('detail-title').textContent = book.title;
  $('detail-author').textContent = book.author;
  $('detail-author').hidden = !book.author;
  $('detail-favorite').hidden = !book.favorite;
  const displayed = hasTextSections(book) ? book.displayPosition : null;
  const page = (displayed?.index ?? book.page ?? 0) + 1;
  const pages = displayed?.count ?? (hasTextSections(book) ? undefined : book.pageCount);
  const audiobook = book.kind === 'audio';
  const actionLabel = audiobook ? 'Open audiobook' : book.opened ? 'Continue reading' : 'Open book';
  $('read-details').innerHTML = icon(audiobook ? 'audio' : 'book', 'icon') + actionLabel;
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
  if (!$('details').open) {
    releaseDetailCover();
    clearShelfPreview();
  }
});
const coverPicker = $('detail-cover-file');
$('change-detail-cover').onclick = () => coverPicker.click();
coverPicker.onchange = async () => {
  const book = detailsBook;
  const file = coverPicker.files[0];
  coverPicker.value = '';
  if (!book || !file) return;
  try {
    const image = await smallCover(file);
    if (!image) throw new Error('Could not read the selected image.');
    if (!books.includes(book)) return;
    const previous = book.cover;
    book.cover = image;
    try { await saveBook(book); }
    catch (error) { book.cover = previous; throw error; }
    renderLibrary();
    if (detailsBook === book && $('details').open) {
      releaseDetailCover();
      showBookModel($('detail-cover'), book, cover(book));
    }
  } catch (error) { detailError(error.message); }
};
$('details-form').addEventListener('invalid', () => { $('edit-details').open = true; }, true);
$('details-form').addEventListener('input', () => { $('detail-error').hidden = true; });

function detailError(message) {
  if (window.AndroidMaterial) return notice(message, true);
  $('detail-error').textContent = message;
  $('detail-error').hidden = false;
}

async function saveDetails(event) {
  event.preventDefault();
  const book = detailsBook;
  const form = $('details-form').elements;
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
    delete book.pendingPublicationMetadata;
    for (const key of ['year','publisher','editor','edition','series','isbn']) book[key] = form[key].value.trim();
    Object.assign(book, { title, author: form.author.value.trim(), favorite: form.favorite.selected,
      tags,
      catalogPageCount: Number(form.catalogPageCount.value) || undefined, spinePages: undefined });
    await saveBook(book);
    for (const name of tags) {
      const key = tagKey(name);
      if (chosenTagIcons.has(key)) tagIcons.set(key, { name, symbol: chosenTagIcons.get(key) });
    }
    localStorage.tagIcons = JSON.stringify([...tagIcons]);
    $('detail-title').textContent = book.title;
    $('detail-author').textContent = book.author;
    $('detail-author').hidden = !book.author;
    if (event.type === 'submit') $('details').close();
    renderLibrary();
    if (event.submitter === $('read-details')) await openBook(book);
  } catch (error) { detailError(error.message || String(error)); }
};

$('details-form').onsubmit = saveDetails;
$('details-form').addEventListener('change', event => { if (event.target.closest('#edit-details')) saveDetails(event); });
function confirmChange(title, message, action) {
  if (window.AndroidMaterial) return new Promise(resolve => {
    const key = crypto.randomUUID();
    confirmations.set(key, resolve);
    emitMaterial('confirm', { key, title, message, action });
  });
  const dialog = $('confirmation');
  if (dialog.open) return Promise.resolve(false);
  $('confirmation-title').textContent = title;
  $('confirmation-message').textContent = message;
  $('confirmation-accept').textContent = action;
  dialog.querySelector('form').onsubmit = event => {
    event.preventDefault();
    dialog.close(event.submitter?.value === 'accept' ? 'accept' : 'cancel');
  };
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
  if (book.displayPosition && hasTextSections(book)) return `Page ${book.displayPosition.index + 1} of ${book.displayPosition.count}`;
  const page = Math.max(1, (book.page ?? 0) + 1);
  const unit = book.kind === 'text' || book.kind === 'epub' ? 'Section' : 'Page';
  return book.pageCount ? `${unit} ${page} of ${book.pageCount}` : `${unit} ${page}`;
}

async function clearActivityReadingPosition(book) {
  const start = book.kind === 'audio' ? '0:00' : 'the beginning';
  const linkedAudio = book.ebookLink ? book : books.find(audio => audio.ebookLink?.bookId === book.id);
  const confirmed = await confirmChange('Clear saved position?',
    `“${book.title}” will start from ${start}. ${linkedAudio ? 'Saved transcription and timing checkpoints will be cleared. ' : ''}Bookmarks, notes, and edits will stay in the book.`, 'Clear position');
  if (!confirmed || !books.includes(book)) return false;
  if (playback?.book === book) stopPlayback({ savePosition: false });
  if (active?.book === book) closeReader();
  if (linkedAudio) {
    if (active?.linkedAudio === linkedAudio || active?.book === linkedEbook(linkedAudio)) closeReader();
    if (playback?.book === linkedAudio) stopPlayback({savePosition:false});
    activity.stop(linkedAudio.id);
    activity.stop(alignmentJobs.get(linkedAudio.id));
    if (jobs.has(linkedAudio.id) || alignmentJobs.has(linkedAudio.id)) await transcriptionQueue;
    window.AndroidWhisper?.acknowledge(linkedAudio.id);
    continuousPreviews.delete(linkedAudio.id);
    previews.delete(linkedAudio.id);
    audioProgress.delete(linkedAudio.id);
    linkedAudio.ebookLink = {bookId: linkedAudio.ebookLink.bookId};
    for (const key of ['continuousTranscript','continuousThrough','transcript','transcriptComplete','pendingTranscription','continuousTranscription']) delete linkedAudio[key];
    linkedAudio.time = 0;
    await saveBook(linkedAudio);
  }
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
  if (!await clearActivityReadingPosition(book)) return false;
  const opened = book.opened;
  book.readingHidden = true;
  delete book.opened;
  try { await saveBook(book); }
  catch (error) {
    delete book.readingHidden;
    book.opened = opened;
    throw error;
  }
  if (localStorage.lastBook === book.id) delete localStorage.lastBook;
  if (localStorage.lastReading === book.id) delete localStorage.lastReading;
  renderLibrary();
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
  const button = event.target.closest('[data-filter],[data-browse]');
  if (!button) return;
  browseField = button.dataset.browse || '';
  filter = button.dataset.filter || 'all';
  if (browseField) $('search').value = '';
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
let editingTag = '';
function editTag(name = '') {
  editingTag = name;
  const form = $('new-tag-form');
  const input = $('new-tag-name');
  input.value = name;
  input.setCustomValidity('');
  form.elements.symbol.value = tagIcons.get(tagKey(name))?.symbol || 'tag';
  form.querySelector('[type=submit]').textContent = name ? 'Save changes' : 'Create tag';
}
$('filter-tag').onclick = () => { editTag(); $('tag-manager').showModal(); };
$('new-tag-name').oninput = event => event.target.setCustomValidity('');
for (const symbol of tagSymbols) {
  const label = document.createElement('label');
  label.innerHTML = '<input type="radio" name="symbol">' + icon(symbol);
  const input = label.firstElementChild;
  input.value = symbol;
  input.checked = symbol === 'tag';
  input.setAttribute('aria-label', symbol);
  $('new-tag-icons').append(label);
}
$('new-tag-form').onsubmit = async event => {
  event.preventDefault();
  const input = $('new-tag-name');
  const name = input.value.trim();
  if (!name) return;
  const key = tagKey(name);
  const oldKey = tagKey(editingTag);
  if (key !== oldKey && (tagIcons.has(key) || books.some(book => book.tags.some(t => tagKey(t) === key)))) {
    input.setCustomValidity('A tag with this name already exists.');
    input.reportValidity();
    return;
  }
  const symbol = event.currentTarget.elements.symbol.value;
  const renamed = books.filter(book => editingTag && editingTag !== name && book.tags.some(t => tagKey(t) === oldKey));
  const updates = renamed.map(book => ({...book, tags:book.tags.map(t => tagKey(t) === oldKey ? name : t)}));
  try {
    if (updates.length) await saveBooks(updates);
  } catch (error) { report(error); return; }
  renamed.forEach((book,i) => { book.tags = updates[i].tags; });
  if (editingTag && tagKey(tag) === oldKey) tag = name;
  tagIcons.delete(oldKey);
  tagIcons.set(key, {name,symbol});
  localStorage.tagIcons = JSON.stringify([...tagIcons]);
  editTag();
  renderLibrary();
};
document.querySelectorAll('[data-close]').forEach(button => button.onclick = () => $(button.dataset.close).close());
document.querySelectorAll('[data-step]').forEach(button => button.onclick = () => {
  const input = $(button.dataset.step);
  if (Number(button.dataset.amount) < 0) input.stepDown();
  else input.stepUp();
  input.dispatchEvent(new Event('change',{bubbles:true}));
});
const settingsForm = $('settings-form');
const updates = native && setupAppUpdates(window.AndroidLibraryWork, settings.automaticUpdates);
function fillForm(form) {
  for (const [name, value] of Object.entries(settings)) {
    const field = form.elements[name];
    if (!field) continue;
    if (typeof value === 'boolean') field.selected = value;
    else field.value = value;
  }
}
function remember(form) {
  for (const [name, value] of Object.entries(defaults)) {
    const field = form.elements[name];
    if (!field || field.disabled) continue;
    settings[name] = typeof value === 'boolean' ? field.selected
      : typeof value === 'number' ? Number(field.value) : field.value.trim();
  }
  localStorage.settings = JSON.stringify(settings);
}
$('settings-btn').onclick = () => {
  fillForm(settingsForm);
  for (const tile of settingsForm.querySelectorAll('[data-format]')) {
    tile.selected = settings.formats.includes(tile.dataset.format);
  }
  $('settings').showModal();
};
settingsForm.querySelectorAll('[data-format]').forEach(chip => chip.onclick = saveSettings);
function saveSettings() {
  if (!settingsForm.checkValidity()) return;
  settings.formats = [...settingsForm.querySelectorAll('[data-format]')].filter(chip => chip.selected)
    .map(tile => tile.dataset.format);
  remember(settingsForm);
  if (updates) updates.setAutomatic(settings.automaticUpdates);
  theme();
}
settingsForm.onchange = saveSettings;
settingsForm.onsubmit = event => { event.preventDefault(); saveSettings(); };
$('manage-btn').onclick = () => {
  $('copy-folder-books').selected = Boolean(settings.copyFolderBooks);
  $('copy-folder-books').closest('label').hidden = !native;
  renderLibrary();
  fillForm($('manage-form'));
  renderFolderSources();
  $('manage').showModal();
};
$('manage-form').onchange = event => {
  settings.copyFolderBooks = $('copy-folder-books').selected;
  remember(event.currentTarget);
  filter = $('manage-filter').value;
  if (filter !== 'all' || tag) browseField = '';
  $('shelf-scroll').scrollTop = 0;
  renderLibrary();
};
$('manage-form').onsubmit = event => event.preventDefault();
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
    const selected = button.dataset.sort === settings.sort;
    button.toggleAttribute('data-selected', selected);
    button.ariaSelected = String(selected);
  }
  sortDialog.showModal();
  sortDialog.querySelector('[data-selected]')?.focus();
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
  if(browseField){browseField='';renderLibrary();return;}
  const source = folderOnShelf();
  if (source) pickFolder(source);
};

const pathWidths = new ResizeObserver(entries => {
  for (const {target} of entries) {
    const overflow = Math.max(0, target.firstElementChild.scrollWidth - target.clientWidth);
    target.style.setProperty('--path-shift', -overflow + 'px');
    target.style.setProperty('--path-time', Math.max(4,overflow / 24) + 's');
    target.toggleAttribute('data-slide', overflow > 1);
  }
});
function renderFolderSources() {
  pathWidths.disconnect();
  const target = $('folder-sources');
  target.replaceChildren();
  for (const source of folderSources) {
    const wrapper = document.createElement('div');
    wrapper.className = 'folder-source-row';
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'reimport-folder-path';
    button.setAttribute('aria-label', 'Import again from ' + source.path);
    button.innerHTML = icon('refresh');
    wrapper.innerHTML = icon('folder');
    const name = document.createElement('span');
    name.className = 'folder-path';
    const label = document.createElement('span');
    label.textContent = source.path;
    name.append(label);
    pathWidths.observe(name);
    button.disabled = importBusy || scanningFolder;
    button.onclick = () => {
      settings.copyFolderBooks = $('copy-folder-books').selected;
      localStorage.settings = JSON.stringify(settings);
      $('manage').close();
      chooseShelfFolder(source.id);
      renderLibrary();
      refreshFolder(source);
    };
    const remove = document.createElement('button');
    remove.type = 'button';
    remove.className = 'remove-folder-path';
    remove.setAttribute('aria-label','Remove folder ' + source.path);
    remove.innerHTML = icon('close');
    remove.disabled = button.disabled;
    remove.onclick = () => {
      folderSources = folderSources.filter(item => item.id !== source.id);
      removedSources.add(source.id);
      localStorage.removedFolderSources = JSON.stringify([...removedSources]);
      localStorage.folderSources = JSON.stringify(folderSources);
      if (shownFolder?.sourceId === source.id) chooseShelfFolder('');
      renderFolderSources();
      renderLibrary();
    };
    wrapper.append(name, button, remove);
    target.append(wrapper);
  }
}
function rememberFolder(source) {
  if (removedSources.delete(source.id)) localStorage.removedFolderSources = JSON.stringify([...removedSources]);
  if (folderSources.some(existing => existing.id === source.id)) return;
  folderSources.push(source);
  localStorage.folderSources = JSON.stringify(folderSources);
}
$('import-folder').onclick = () => {
  if (importBusy || scanningFolder) return;
  settings.copyFolderBooks = $('copy-folder-books').selected;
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
async function audioDocument(book, blob, signal) {
  if (book.folderFile || !native || !blob?.size) return book.folderFile;
  // Legacy copied imports may have a second library record for the same file.
  // A filename alone is insufficient to reuse that record's folder permission.
  const candidates = [book,...books.filter(other => other !== book && other.filename === book.filename)];
  for (const candidate of candidates) {
    const [tree,path] = sourceParts(candidate);
    if (!path || !folderSources.some(source => source.tree === tree)) continue;
    try {
      const response = await fetch('/folder-import/lookup?' + new URLSearchParams({tree,path}), {signal});
      if (!response.ok) continue;
      const ref = {...await response.json(), tree};
      if (ref.size !== blob.size) continue;
      const n = Math.min(16384,blob.size);
      let same = true;
      for (const start of new Set([0,Math.floor((blob.size-n)/2),blob.size-n])) {
        const chunk = await fetch(folderDocumentUrl(ref) + '&start=' + start + '&end=' + (start+n), {signal});
        if (!chunk.ok) { same = false; break; }
        const disk = new Uint8Array(await chunk.arrayBuffer());
        const copy = new Uint8Array(await blob.slice(start,start+n).arrayBuffer());
        if (disk.length !== n || !copy.every((byte,i) => byte === disk[i])) {same = false; break;}
      }
      if (same) return ref;
    } catch { signal.throwIfAborted(); }
  }
}

async function reuseSampledNarration(book, file, signal) {
  const link = book.ebookLink;
  if (!(file instanceof Blob) || !link || link.sampledTranscript?.length || book.transcript?.length) return;
  for (const other of books) {
    if (other === book || other.filename !== book.filename || other.folderFile ||
        other.ebookLink?.bookId !== link.bookId || !other.ebookLink.sampledTranscript?.length) continue;
    const candidate = (await openFiles(other.id))?.files?.[0];
    if (!candidate || candidate.size !== file.size || !file.size) continue;
    const size = Math.min(32768,file.size);
    let matches = true;
    for (const offset of [0,Math.floor((file.size-size)/2),file.size-size]) {
      const [a,b] = await Promise.all([file,candidate].map(f=>f.slice(offset,offset+size).arrayBuffer()));
      const bytes = new Uint8Array(b);
      if (!new Uint8Array(a).every((v,i)=>v===bytes[i])) { matches = false; break; }
    }
    signal.throwIfAborted();
    if (!matches || book.ebookLink !== link) continue;
    book.ebookLink = {...link,sampledTranscript:other.ebookLink.sampledTranscript,sampleWindows:other.ebookLink.sampleWindows ?? []};
    persist(book);
    return;
  }
}
const coverQueue = new Set();
let generatingCovers = false;
let shelfSizesChanged = false;
let lastSizeRefresh = 0;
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
async function applyPublicationMetadata(book, source, signal) {
  const fields = await publicationMetadata(book.filename, source, signal);
  if (!book.pendingPublicationMetadata) return;
  for (const [key, value] of Object.entries(fields)) {
    const filenameTitle = key === 'title' && book.title === book.filename.replace(/\.[^.]+$/, '');
    if (value && (!book[key] || filenameTitle)) book[key] = value;
  }
  delete book.pendingPublicationMetadata;
}

function queueFolderCover(book) {
  const needsCover = ['manga', 'epub'].includes(book.kind) &&
    ((!book.cover && !book.coverChecked) || book.cover?.size > 256 * 1024);
  if (book.folderFile && (book.pendingPublicationMetadata || needsCover || (!book.pageCount && book.kind !== 'audio'))) coverQueue.add(book);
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
        const needsCount = !candidate.pageCount;
        if (candidate.pendingPublicationMetadata) {
          const ref = candidate.folderFile;
          const source = await folderFile({ ...ref, name: candidate.filename, url: folderDocumentUrl(ref) }, undefined, true);
          await applyPublicationMetadata(candidate, source).catch(() => { delete candidate.pendingPublicationMetadata; });
          shelfSizesChanged = true;
        }
        const folderPdf = candidate.kind === 'pdf';
        const entry = !folderPdf && candidate.kind !== 'audio' && (!candidate.cover || needsCount) ? await readBookFiles(candidate) : undefined;
        const first = entry?.sources?.[0];
        let image = candidate.cover || (!candidate.coverChecked && first ? await first.loadImage() : undefined);
        if (!image && !candidate.coverChecked && candidate.kind === 'epub' && entry?.files?.[0]) {
          image = await epubCover(entry.files[0]);
        }
        if (image && image.size < 24 * 1024 * 1024 && (image !== candidate.cover || image.size > 256 * 1024)) candidate.cover = await smallCover(image) || candidate.cover;
        if (entry?.sources?.length) candidate.pageCount = entry.sources.length;
        const file = entry?.files?.[0];
        if (needsCount && folderPdf) {
          const pdf = await loadPdf();
          const task = pdf.getDocument({url:folderDocumentUrl(candidate.folderFile),isEvalSupported:false});
          try { candidate.pageCount = (await task.promise).numPages; } finally { await task.destroy(); }
        } else if (needsCount && file) {
          if (candidate.kind === 'epub') candidate.pageCount = await epubPages(file, true);
          else if (candidate.kind === 'text') candidate.pageCount = (await plainPages(candidate.filename,file)).length;
        }
        if (needsCount && candidate.pageCount) shelfSizesChanged = true;
        candidate.coverChecked = true;
        if (books.includes(candidate)) await saveBook(candidate);
        if (candidate.cover) {
          const shelfBook = $('shelves').querySelector(`[data-book-id="${CSS.escape(candidate.id)}"]`);
          const updateFaces = (root, urls) => {
            const front = root?.querySelector('.inspection-front .cover');
            const back = root?.querySelector('.inspection-back .cover');
            if (!front || !back) return;
            const oldUrl = front.querySelector('img')?.src;
            const art = cover(candidate, urls);
            front.replaceWith(art);
            back.replaceWith(art.cloneNode(true));
            if (oldUrl) {
              URL.revokeObjectURL(oldUrl);
              const retained = urls?.indexOf(oldUrl) ?? -1;
              if (retained >= 0) urls.splice(retained, 1);
            }
          };
          if (shelfBook) updateFaces(shelfBook, shelfRows.get(shelfBook.closest('.shelf'))?.urls);
          if ($('details').open && detailsBook === candidate) updateFaces($('detail-cover'));
        }
      }
    } catch { /* A missing folder file can be retried on rescan. */ }
    if (shelfSizesChanged && (!coverQueue.size || performance.now()-lastSizeRefresh > 12000) &&
        !active && !document.querySelector('dialog[open], .book-extracted, #shelf-scroll:active')) {
      shelfSizesChanged = false;
      lastSizeRefresh = performance.now();
      showImportedBooks();
    }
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
  const indexedBooks = new Map(books.filter(book => book.sourceKey).map(book => [book.sourceKey, book]));
  const sourceKeys = new Set(indexedBooks.keys());
  const keyFor = (path, index) => folder ? JSON.stringify([folder.id, path, index]) : undefined;
  const pendingIndex = [];
  function publish(book) {
    books.push(book);
    if (book.sourceKey) { sourceKeys.add(book.sourceKey); indexedBooks.set(book.sourceKey, book); }
    if (book.folderFile) queueFolderCover(book);
    else measureBook(book);
    added++;
    activity.update(operation, added + (added === 1 ? ' book imported' : ' books imported'));
    showImportedBooks();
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
    if (supportsPublicationMetadata(book.filename)) {
      book.pendingPublicationMetadata = true;
      if (!item.folderFile) {
        await applyPublicationMetadata(book, item.metadataSource || item.files[0], signal).catch(() => { delete book.pendingPublicationMetadata; });
        signal.throwIfAborted();
      }
    }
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
      if (!settings.formats.includes(importFormat(kind,file.name))) {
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
          const existing = indexedBooks.get(key);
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
          const existing = indexedBooks.get(keyFor(file.path, []));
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
          if (!settings.formats.includes(importFormat(item.kind,item.filename))) {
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
      const existing = indexedBooks.get(key);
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
  if (!restoreSystemBars && window.AndroidMaterial) return;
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
  if (show && window.AndroidMaterial) publishAudio();
  if (!show && (top.contains(document.activeElement) || footer?.contains(document.activeElement))) {
    body.focus({ preventScroll: true });
  }
  $('reader').toggleAttribute('data-controls', show);
  top.inert = !show;
  if (footer) footer.inert = !show;
  const hint = show
    ? 'Tap the middle of the page or press Enter to hide reading controls.'
    : 'Tap the middle of the page or press Enter to show reading controls.';
  body.setAttribute('aria-description', hint + (state.linkedAudio ? ' Double-tap a word to play from there.' : ''));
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
const linkedCoverUrls = [];
let choosingLinkFor;
const linkedEbook = book => books.find(ebook => ebook.id === book.ebookLink?.bookId);
const hasSampling = () => Boolean(window.AndroidWhisper?.startSampled);

function renderLinkedEbookDetails(book) {
  $('detail-link-label').textContent = linkedEbook(book) ? 'Linked ebook' : 'Link an ebook';
  $('detail-linked-ebook').textContent = linkedEbook(book)?.title || 'Choose a book from your library';
}

function releaseLinkedCovers() {
  for (const url of linkedCoverUrls.splice(0)) URL.revokeObjectURL(url);
}
$('link-ebook').addEventListener('close', releaseLinkedCovers);
function updateLinkEditor() {
  const ebook = linkedEbook(linkingBook);
  const pair = $('linked-cover-pair');
  $('link-browse-library').hidden = Boolean(ebook);
  $('link-remove-book').hidden = !ebook;
  pair.hidden = !ebook;
  releaseLinkedCovers();
  pair.replaceChildren();
  if (ebook) {
    pair.setAttribute('aria-label', linkingBook.title + ' audiobook linked to ' + ebook.title);
    pair.append(cover(linkingBook, linkedCoverUrls), cover(ebook, linkedCoverUrls));
    pair.insertAdjacentHTML('beforeend', icon('link'));
  }
}

function openLinkEditor(book) {
  linkingBook = book;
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
  $('library-link-label').textContent = 'Select an ebook to link';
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
$('link-remove-book').onclick = async () => {
  const book = linkingBook;
  try {
    await saveEbookLink(book);
    updateLinkEditor();
    if (active?.linkedAudio === book) await openBook(book);
  } catch (error) { $('link-ebook-feedback').textContent = error.message; }
};

async function saveEbookLink(book, ebook) {
  const previous = book.ebookLink;
  if (previous?.bookId === ebook?.id) return false;
  activity.stop(alignmentJobs.get(book.id));
  alignmentJobs.delete(book.id);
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
    const changed = await saveEbookLink(audio, ebook);
    if (changed && (audio.transcript?.length || audio.continuousTranscript?.length || hasSampling())) queueEbookAlignment(audio, ebook);
    $('details').close();
    endLinkBrowsing();
  } catch (error) { detailError(error.message); }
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
  const pages = await loadTextSections(book, blob);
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
  const document = await audioDocument(book,blob,signal);
  if (!book.folderFile && !blob?.size) throw new Error('The audiobook file is empty or missing.');
  if (!document && blob?.size > maximum) throw new Error('The copied audio exceeds the configured transcription size limit.');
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
        }, probeSignal, false, { center, seconds, document, bookId: document ? undefined : cacheKey });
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
  const { language, maxAudioMiB } = settings;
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
    let transcript = book.continuousTranscript ?? book.transcript;
    let duration;
    let sampleWindows;
    if (!transcript?.length) {
      sampled = true;
      activity.update(id, 'Sampling audio');
      ({ transcript, duration, windows: sampleWindows } = await sampleAudiobookAdaptively(
        book, text, id, signal, language.toLowerCase(), quick ? "cpu" : "auto", maxAudioMiB * 1024 * 1024, quick,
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
    if (alignmentJobs.get(book.id) === id) alignmentJobs.delete(book.id);
    activity.finish(id, status);
    if ($('link-ebook').open && linkingBook === book) {
      updateLinkEditor();
      $('link-ebook-feedback').textContent = message || status;
    } else if (message) notice(message, status === 'Matching failed', 4200);
  });
}

function enqueue(book, engine = settings.engine, continuous = book.continuousTranscription === 'running') {
  if (jobs.has(book.id)) return;
  const device = engine === 'device' && deviceAvailable;
  if (continuous && book.transcriptionPaused) return;
  if (engine === 'device' && !device) {
    notice('On-device Whisper is available in the Android app.', true);
    return;
  }
  let url;
  if (!device) {
    try { url = validateEndpoint(settings.endpoint); }
    catch { notice('Configure the transcription server in Settings.', true); return; }
  }
  const { language, token, maxAudioMiB } = settings;
  jobs.add(book.id);
  const signal = activity.start(book.id, book.title, 'Queued for transcription');
  updateAudioProgress(book, {stage:'Queued', backend:'Preparing'});
  book.pendingTranscription = engine;
  persist(book);
  if (!continuous) notice('Queued transcription for ' + book.title + '.');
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
    const direct = device && window.AndroidFolders?.transcribeDocument;
    const item = direct && book.folderFile ? undefined : await readBookFiles(book, signal);
    const document = direct ? await audioDocument(book,item?.files?.[0],signal) : undefined;
    if ((!document && !item) || !books.includes(book)) return;
    if (!document) {
      const audioSize = item.files[0].size;
      if (!audioSize) throw new Error('The audiobook file is empty.');
      if (!(device && window.AndroidWhisper.hasWork(book.id)) && audioSize > maxAudioMiB * 1024 * 1024)
        throw new Error(`Audio exceeds your ${maxAudioMiB} MiB limit. Use linked reading to transcribe short passages.`);
    }
    const update = detail => { if (!continuous && (!active || active.book === book)) notice('Transcribing ' + book.title + detail); };
    activity.update(book.id, device ? 'On-device transcription' : 'Server transcription');
    update(device ? ' on this device…' : ' on the server…');
    let data;
    if (device) {
      // Keep sustained read-along work off the GPU that draws the reader and Android UI.
      const backendChoice = continuous ? 'cpu' : 'auto';
      let nextPreviewSave = 0;
      let previewChanged = false;
      data = await transcribeOnDevice(book.id, item?.files[0], language.toLowerCase(), backendChoice, (percent, batch, backend, through, more) => {
        if (continuous && through > 0) book.continuousThrough = through;
        const progress = updateAudioProgress(book, {percent, backend, through});
        update(' · ' + (backend || 'On device') + ' · ' + progress.label);
        activity.update(book.id, backend || 'On device', progress.percent || undefined);
        if (!batch.length) return;
        if (continuous) {
          const stream = continuousPreviews.get(book.id) ?? book.continuousTranscript ?? [];
          for (const segment of batch) {
            if (!stream.length || segment.start > stream.at(-1).start) {
              stream.push(segment);
              previewChanged = true;
            }
          }
          book.continuousTranscript = stream;
          continuousPreviews.set(book.id, stream);
          if (!more && previewChanged) {
            // Android already checkpoints every chunk. Limit full IndexedDB
            // clones of long books. The final save also runs on pause/stop.
            if (performance.now() >= nextPreviewSave) {
              persist(book);
              nextPreviewSave = performance.now() + 30000;
            }
            previewChanged = false;
            active?.updateContinuousNarration?.(book);
          }
          return;
        }
        const preview = previews.get(book.id) || [];
        for (const segment of batch) preview.push(segment.text.trim());
        previews.set(book.id, preview);
        if (active?.book === book && $('transcript')) renderTranscript(active);
      }, signal, false, undefined, document, (fraction,remaining) => {
        const detail = Math.round(fraction*100) + '% prepared' + (remaining >= 1 ? ' · ~' + Math.ceil(remaining) + ' s left' : '');
        updateAudioProgress(book, {stage:'Preparing', fraction, backend:'Preparing audio'});
        activity.update(book.id,'Preparing audio · ' + detail);
      });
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
    if (continuous && book.transcript?.length) book.continuousTranscript = transcript;
    else {
      book.transcript = transcript;
      delete book.continuousTranscript;
      if (!continuous) book.edits = {};
    }
    book.transcriptComplete = true;
    delete book.continuousThrough;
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
    if (continuous) {
      book.continuousTranscription = book.continuousTranscription === 'yielding' ? 'deferred' :
        stopped || signal.aborted ? 'stopped' : failed ? 'failed' : 'complete';
      continuousPreviews.delete(book.id);
      active?.updateContinuousNarration?.(book);
    }
    active?.refreshTranscriptionProgress?.(book);
    try {
      if (books.includes(book)) await saveBook(book);
      if (device) {
        if (!failed && !stopped && !signal.aborted) window.AndroidWhisper.acknowledge(book.id);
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

const loadingEpubs = new WeakMap();
async function loadTextSections(book, blob) {
  if (book.kind !== 'epub') return plainPages(book.filename, blob);
  if (loadingEpubs.has(book)) return loadingEpubs.get(book);
  const load = (async () => {
    const pages = await epubPages(blob);
    if (book.epubLayout === 2 || !books.includes(book)) return pages;
    const linked = books.filter(b => b.ebookLink?.bookId === book.id);
    let changed = [];
    if (book.page || book.pageOffset || linked.length || Object.keys(book.edits).length ||
        Object.keys(book.marks).length || Object.keys(book.ink).length) {
      const previous = await epubPages(blob, false, true);
      if (!books.includes(book)) return pages;
      changed = rebaseEpub(book,previous,pages,linked);
      if (!changed) {
        notice('Kept the previous layout to protect an edited or annotated passage.');
        return previous;
      }
    }
    book.epubLayout = 2;
    await saveBooks([book,...changed]);
    return pages;
  })();
  loadingEpubs.set(book,load);
  try { return await load; } finally { loadingEpubs.delete(book); }
}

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
  const state = active = { book, linkedAudio: audiobook, ticket, pageTicket: 0, tool: 'read', color: '#b64f34', size: 4, immersive, chromeOpen: false };
  $('library').hidden = true;
  reader.hidden = false;
  reader.dataset.kind = book.kind;
  reader.toggleAttribute('data-immersive', immersive);
  window.AndroidLibraryWork?.setImmersive?.(immersive);
  const reflowable = hasTextSections(book);
  reader.innerHTML = `<div id="reader-top-overlay"><header class="reader-head">${iconButton('reader-back', 'back', 'Library')}
    <div class="reader-heading"><small id="reader-kind"></small><h1 id="reader-title"></h1></div>

    ${!immersive ? iconButton('bookmark', 'bookmark', 'Bookmark') : ''}</header>
    ${immersive ? '' : '<md-linear-progress id="reader-progress" aria-label="Audiobook progress"></md-linear-progress>'}
    ${reflowable ? readingAppearance : ''}</div>
    ${immersive ? '<md-linear-progress id="reader-progress" class="reading-meter" aria-label="Reading progress"></md-linear-progress>' : ''}
    <output id="pages-left" hidden></output>
    <section id="reader-body" aria-label="Book content"${immersive ? ' tabindex="0"' : ''}><span class="book-loading" role="status" aria-label="Opening book"><m3e-loading-indicator aria-hidden="true"></m3e-loading-indicator></span></section>`;
  if (immersive) {
    toggleReadingChrome(state, true);
    const body = $('reader-body');
    body.addEventListener('book-note', ({detail}) => {
      if (state.tool !== 'read') return;
      if (window.AndroidMaterial) return window.AndroidMaterial.event('note', JSON.stringify(detail));
      const dialog = document.createElement('dialog');
      dialog.className = 'editorial-dialog book-note';
      dialog.innerHTML = '<h2>Book note</h2><p></p><button type="button">Close</button>';
      dialog.querySelector('p').textContent = detail;
      dialog.querySelector('button').onclick = () => dialog.close();
      dialog.onclose = () => dialog.remove();
      body.append(dialog);
      dialog.showModal();
    });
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
        await reuseSampledNarration(audiobook,audio,sourceController.signal);
        if (ticket !== generation) return;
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
  const spacing = $('line-spacing');
  spacing.value = String([1.4,1.65,1.9].includes(book.readingLeading) ? book.readingLeading : 1.65);
  spacing.onchange = () => {
    book.readingLeading=Number(spacing.value);
    updateAppearance();
    persist(book);
  };
  $('close-appearance').onclick = () => { toggle.click(); toggle.focus(); };
  for (const [axis, key, initial] of [['x','readingMarginX',20],['y','readingMarginY',36]]) {
    const slider = $('reading-margin-' + axis);
    slider.value = Math.max(Number(slider.min), book[key] ?? initial);
    const apply = () => body.style.setProperty('--page-margin-' + axis, slider.value + 'px');
    apply();
    slider.onchange = () => {
      book[key] = Number(slider.value);
      apply();
      state.repaginate?.();
      persist(book);
    };
  }
  const minimum = 80;
  const maximum = 150;
  const clampSize = value => Math.max(minimum, Math.min(maximum, Math.round(value)));
  let size = clampSize(Number(book.readingSize) || 100);
  let font = book.readingFont === 'sans' ? 'sans' : 'serif';
  function updateAppearance() {
    body.style.setProperty('--text-scale', size / 100);
    body.dataset.typeface = font;
    // The stored values identify the three existing reader presets.
    body.style.setProperty('--reading-leading',({'1.4':1.15,'1.65':1.35,'1.9':1.6})[spacing.value] ?? 1.35);
    $('reading-scale').value = size + '%';
    smaller.disabled = size <= minimum;
    larger.disabled = size >= maximum;
    for (const button of fonts) {
      const selected = button.dataset.readingFont === font;
      button.variant = selected ? 'filled' : 'tonal';
      button.setAttribute('aria-pressed', String(selected));
    }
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
    toggleReadingChrome(state, true);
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
        index => sectionStyles(state, index), controller.signal, book);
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
  const toolSize = new ResizeObserver(() => {
    $('reader').style.setProperty('--reader-tools-height', `${toolbar.offsetHeight}px`);
  });
  toolSize.observe(toolbar);
  const releaseTools = state.dispose;
  state.dispose = () => { toolSize.disconnect(); releaseTools?.(); };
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
  if (searchable) {
    const sourcePage = match => displayFor(state, match.page, match.start);
    const highlightButton = $('highlight-in-book');
    let highlightedIndex = -1;
    function moveHighlight(direction) {
      const ranges = savedRanges(book.ink);
      if (!ranges.length) { notice('No saved highlights'); return; }
      highlightedIndex = Math.max(0, Math.min(ranges.length - 1, highlightedIndex + direction));
      const match = ranges[highlightedIndex];
      $('highlight-navigation').hidden = false;
      $('highlight-number').textContent = `${highlightedIndex + 1} / ${ranges.length}`;
      $('previous-highlight').disabled = highlightedIndex === 0;
      $('next-highlight').disabled = highlightedIndex === ranges.length - 1;
      state.readingMoved?.();
      if (state.paginating) setHighlightAnchor(state, match);
      else gotoDisplayPage(state, sourcePage(match), match, match.start);
      toggleReadingChrome(state, true);
    }
    highlightButton.onclick = () => {
      const nav = $('highlight-navigation');
      if (nav.hidden) { highlightedIndex = -1; moveHighlight(1); }
      else nav.hidden = true;
      highlightButton.selected = !nav.hidden;
    };
    $('previous-highlight').onclick = () => moveHighlight(-1);
    $('next-highlight').onclick = () => moveHighlight(1);
    $('highlight-phrases').onclick = () => {
      const article = document.createElement('dialog');
      article.className = 'reader-highlight-extract editorial-dialog';
      article.setAttribute('aria-label','Highlighted phrases');
      article.innerHTML = `<header><h2>Highlighted phrases</h2></header>`;
      article.insertAdjacentHTML('beforeend',iconButton('close-highlight-extract','close','Close highlighted phrases','data-close="highlight-extract"'));
      const close = article.querySelector('#close-highlight-extract');
      close.classList.add('menu-close');
      close.onclick = () => article.close();
      article.onclose = () => { article.remove(); toggleReadingChrome(state, true); highlightButton.focus(); };
      for (const range of savedRanges(book.ink)) {
        const quote = sectionText(state, range.page)?.slice(range.start, range.end).trim();
        if (!quote) continue;
        const paragraph = document.createElement('p');
        paragraph.textContent = quote;
        article.append(paragraph);
      }
      if (!article.querySelector('p')) article.append('No saved highlights');
      app.append(article);
      article.showModal();
      close.focus();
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
    wordAt: (x, y) => {
      if (!state.seekWord) return;
      const hit = tappedWord(x, y);
      if (!hit) return;
      const fragment = state.displayPages?.[displayIndex(state) + (hit.spread ? 1 : 0)];
      return { section: fragment?.section ?? hit.pdfPage ?? book.page, offset: (fragment?.start ?? 0) + hit.offset };
    },
    doubleTapWord: ({section, offset}) => state.seekWord(section, offset),
    centerTap: () => toggleReadingChrome(state),
    setTurning: turning => { state.turning = turning; },
  });
  const turn = direction => gotoDisplayPage(state, displayIndex(state) + direction * (body.dataset.layout === 'spread' ? 2 : 1));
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
  $('page-marks').onclick = event => {
    const mark = event.target.closest('[data-mark]');
    if (!mark) return;
    const [section, offset] = bookmarkPosition(mark.dataset.mark);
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
  const adjustments = $('ink-adjustments');
  const instruments = panel.querySelector('.ink-instruments');
  function showAdjustments(button) {
    selectTool(button.dataset.tool);
    adjustments.hidden = false;
    button.setAttribute('aria-expanded', 'true');
  }
  instruments.onkeydown = event => {
    if ((event.key === 'ArrowUp' || event.key === 'ContextMenu') && event.target.dataset.tool) {
      event.preventDefault();
      showAdjustments(event.target);
      $('ink-color').focus();
    }
  };
  function selectTool(tool) {
    adjustments.hidden = true;
    state.pageTurns?.cancel();
    state.tool = tool;
    const drawing = tool !== 'read';
    $('reader-body').classList.toggle('drawing', drawing);
    normalTools.hidden = drawing;
    panel.hidden = !drawing;
    for (const button of $('ink-tools').querySelectorAll('[data-tool]')) {
      button.setAttribute('aria-pressed', button.dataset.tool === tool);
      button.setAttribute('aria-expanded', 'false');
    }
  }
  state.selectTool = selectTool;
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
    if (button) showAdjustments(button);

  };
  $('ink-color').oninput = event => { state.color = event.target.value; };
  const widthSlider = $('ink-size');
  widthSlider.oninput = widthSlider.onchange = () => {
    state.size = Number(widthSlider.value);
    $('ink-width-value').textContent = state.size + ' px';
  };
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
  let scriptWords;
  let alignScript;
  let transcriptCues;
  let measuredOnsets = new Map();
  let previewCursor = 0;
  let previewCues = [];
  let cues = [];
  let silence = [];
  const following = true;
  let confidencePage;
  const pageOffsets = new WeakMap();
  function offsetsFor(element) {
    if (!pageOffsets.has(element)) pageOffsets.set(element, textOffsets(element));
    return pageOffsets.get(element);
  }
  let omissions = [];
  function omissionAt(offset) {
    const item = omissions[lastStartedIndex(omissions, offset, item => item.offset)];
    return item && offset < item.endOffset ? item : undefined;
  }
  const sentenceSegmenter = typeof Intl.Segmenter === 'function'
    ? new Intl.Segmenter(undefined, { granularity: 'sentence' }) : undefined;
  let highlighted;
  let browsing = false;
  function setBrowsing(value) { browsing = value; }
  const openingCache = {};
  const repairBackend = /Adreno.*735/i.test(JSON.parse(window.AndroidWhisper?.hardware?.() || "{}").gpu || "") ? "cpu" : "auto";
  const windowInputKey = crypto.randomUUID();
  let checkingNarration = false;
  const timingWork = new AbortController();
  const canPrepare = Boolean(window.AndroidWhisper?.startWindow);
  const batteryPaused = () => Boolean(window.AndroidWhisper?.batteryPaused?.());
  let lowBattery = batteryPaused();
  const workPaused = () => lowBattery || Boolean(audiobook.transcriptionPaused);
  let waitingForPower = workPaused();
  function beginContinuousTranscription() {
    if (!canPrepare || waitingForPower || audiobook.transcriptComplete || !audiobook.ebookLink || audiobook.continuousTranscription ||
        jobs.has(audiobook.id) || alignmentJobs.has(audiobook.id)) return;
    audiobook.continuousTranscription = 'running';
    enqueue(audiobook, 'device', true);
  }
  const canCtc = Boolean(audiobook.folderFile && window.AndroidFolders?.alignCtc);
  const italianPack = Boolean(window.AndroidFolders?.hasItalianAcoustics?.());
  let localItalian = false;
  let ctcRetryAt = 0;
  let nextLiveCheck = 0;
  let showProgressAfter = 0;
  let clearNarrationStatus;
  let narrationStatus;
  let liveCheck;
  const buffer = narrationBuffer();
  let plannedPage;
  let checkSeekWindow = true;
  const checkedSeekWindows = new Set();
  let locatedCues = [];
  const nextAcousticAttempt = new Map();
  let tryLive = false;
  const weakChecks = new Map();
  const checkBucket = time => Math.floor(time / 12);
  function offsetAtTime(time) {
    const index = lastStartedIndex(cues, time);
    const cue = cues[index];
    if (cue && time <= cue.end) return cue.offset;
    return estimateNarrationGap(speech, cue, cues[index + 1], time, 'offset', silence);
  }

  function keepLocated(matches, ctc = true) {
    if (!matches.length || active !== state || linkedEbook(audiobook) !== state.book) return;
    const previous = audiobook.ebookLink;
    const windows = previous.repairWindows ?? [];
    const known = new Set(windows.filter(window => window.located).flatMap(window => window.cues.map(cue => cue.offset)));
    const added = matches.filter(cue => !known.has(cue.offset));
    if (!added.length) return;
    audiobook.ebookLink = {...previous, repairWindows: [...windows, {located:true, ctc, refined:true, cues:added}]};
    persist(audiobook);
    refreshTimings();
  }

  let tapProbe;
  async function decodeProbe(center, excerpt, signal) {
    const bridge = window.AndroidFolders;
    const reference = audiobook.folderFile;
    const id = crypto.randomUUID();
    const deadline = performance.now() + 45000;
    const waitForWorker = () => new Promise(resolve => setTimeout(resolve, 200));
    while (!bridge.alignItalianClip(reference.tree, reference.documentId, id, center, excerpt, '', 0)) {
      if (performance.now() >= deadline || waitingForPower) return;
      await waitForWorker();
      signal.throwIfAborted();
    }
    try {
      while (performance.now() < deadline && !waitingForPower) {
        signal.throwIfAborted();
        const raw = bridge.takeCtc(id);
        if (raw) return JSON.parse(raw).heard;
        await waitForWorker();
      }
    } finally { bridge.discardCtc(id); }
  }

  let tapDocument = audiobook.folderFile;
  async function whisperTapMatches(center, signal) {
    const id = crypto.randomUUID();
    let result;
    if (jobs.has(audiobook.id)) {
      result = await transcribePriorityClip(audiobook.id, id, center, undefined, signal);
    }
    if (!result) {
      signal.throwIfAborted();
      const blob = tapDocument ? undefined : (await openFiles(audiobook.id))?.files?.[0];
      tapDocument ??= await audioDocument(audiobook, blob, signal);
      signal.throwIfAborted();
      if (!tapDocument && !blob) return [];
      result = await transcribeOnDevice(id, blob, (settings.language || '').toLowerCase(), repairBackend,
        () => {}, signal, false, {center, seconds:24, document:tapDocument, bookId:windowInputKey});
    }
    signal.throwIfAborted();
    const segments = normalizeTranscript(result);
    const exact = sequentialNarrationWords(text, orderedCues(alignScript(segments)), segments);
    if (exact.length >= 12) return exact;
    // Proper names often break an exact run. Locate the passage by its other
    // distinctive words, then retain only words actually timed by Whisper.
    const guided = guideNarration(text, segments, scriptWords).filter(cue => !cue.estimated);
    return guided.length > exact.length ? guided : exact;
  }

  async function locatePrintedWord(word, initial, signal, useWhisper = false) {
    const pivot = lastStartedIndex(scriptWords, word.offset, item => item.offset);
    const left = scriptWords[Math.max(0, pivot - 12)];
    const right = scriptWords[Math.min(scriptWords.length - 1, pivot + 12)];
    const excerpt = text.slice(left.offset, right.endOffset).slice(0, 450);
    let center = initial;
    let lower, upper, nearest;
    let predicted = initial;
    const tried = new Set();
    for (let attempt = 0; attempt < 6; attempt++) {
      signal.throwIfAborted();
      if (waitingForPower || active !== state || playback?.book !== audiobook) return;
      const bucket = Math.round(center / 6);
      if (tried.has(bucket)) {
        // Shift the clip boundary so the recognizer hears different context.
        center = bucket*6 + (attempt % 2 ? -6 : 6);
        continue;
      }
      tried.add(bucket);
      const matches = useWhisper ? await whisperTapMatches(bucket * 6, signal)
        : locateDecodedPassage(await decodeProbe(bucket * 6, excerpt, signal), alignScript);
      signal.throwIfAborted();
      if (!matches.length) {
        // A clip of credits, silence or changed wording may have no unique phrase.
        center = predicted + (attempt % 2 ? -1 : 1) * Math.ceil((attempt+1)/2) * 12;
        continue;
      }
      keepLocated(matches, !useWhisper);
      const hit = matches.find(cue => word.offset >= cue.offset && word.offset < cue.endOffset);
      if (hit) return hit;
      const before = matches.filter(cue => cue.offset < word.offset).at(-1);
      const after = matches.find(cue => cue.offset > word.offset);
      if (before && (!lower || before.offset > lower.offset)) lower = before;
      if (after && (!upper || after.offset < upper.offset)) upper = after;
      nearest = [lower,upper].filter(Boolean).sort((a,b) =>
        Math.abs(a.offset-word.offset)-Math.abs(b.offset-word.offset))[0];
      if (lower && upper) {
        center = narrationProbeCenter(speech, lower, upper, word.offset);
        if (!Number.isFinite(center)) break;
        if (upper.start - lower.end < 8) return {start:center, estimated:true};
      } else {
        const edge = before ?? after;
        const units = speech.unitsAt(word.offset) - speech.unitsAt(edge.offset);
        center = edge.start + units / (speech.rateAt?.(edge.start) || speech.unitsPerSecond || 3);
      }
      center = Math.max(0, Math.min(audioElement.duration, center));
      if (!Number.isFinite(center) || Math.abs(center - initial) > 600) break;
      predicted = center;
    }
    if (nearest && Math.abs(nearest.offset-word.offset) <= 120) {
      return {start:nearest.start, estimated:true};
    }
  }

  async function tryAheadCtc(center, reference, signal, target, seekBucket) {
    let excerpt = target;
    if (!excerpt) {
      const begin = offsetAtTime(center - 4.5);
      const end = offsetAtTime(center + 4.5);
      const firstTimed = cues[Math.max(0,lastStartedIndex(cues,center-4.5))];
      const lastTimed = cues[lastStartedIndex(cues,center+4.5)];
      if (!Number.isFinite(begin ?? firstTimed?.offset) || !Number.isFinite(end ?? lastTimed?.offset)) return false;
      const first = speech.wordAt(begin ?? firstTimed.offset);
      const last = speech.wordAt(end ?? lastTimed.offset);
      if (!first || !last || first.offset >= last.offset) return false;
      excerpt = text.slice(first.offset, last.endOffset);
    }
    if (excerpt.length < 24 || excerpt.length > (localItalian ? 420 : 230)) return false;
    const id = crypto.randomUUID();
    const bridge = window.AndroidFolders;
    if (localItalian) {
      let pcm = '', origin = 0;
      if (center < 400 && /\.mp3$/i.test(audiobook.filename) && globalThis.OfflineAudioContext) {
        const clip = await openingAudioWindow(audioSource(audiobook), Math.round(center / 6) * 6, signal, openingCache);
        if (clip) {
          origin = clip.start;
          pcm = await new Promise((resolve,reject) => {
            const reader = new FileReader();
            reader.onload = () => resolve(reader.result.split(',')[1]);
            reader.onerror = () => reject(reader.error);
            reader.readAsDataURL(clip.blob.slice(44));
          });
        }
      }
      signal.throwIfAborted();
      const timeout = performance.now() + (seekBucket===undefined ? 0 : 8000);
      while (!bridge.alignItalianClip(reference.tree,reference.documentId,id,center,excerpt,pcm,origin)) {
        if (performance.now()>=timeout) return false;
        await new Promise(resolve=>setTimeout(resolve,250));
        signal.throwIfAborted();
      }
    } else if (!bridge.alignCtc(reference.tree, reference.documentId, id, center, excerpt)) return false;
    try {
      const deadline = performance.now() + (localItalian ? 60000 : 23000);
      while (performance.now() < deadline) {
        signal.throwIfAborted();
        const response = bridge.takeCtc(id);
        if (!response) {
          await new Promise(resolve => setTimeout(resolve, 300));
          continue;
        }
        const result = JSON.parse(response);
        if (result.format !== 'alessandria-ctc-v1' || result.reference !== excerpt) return false;
        signal.throwIfAborted();
        if (localItalian) keepLocated(locateDecodedPassage(result.heard,alignScript));
        if (seekBucket!==undefined) {
          checkedSeekWindows.add(seekBucket);
          if (checkedSeekWindows.size>32) checkedSeekWindows.delete(checkedSeekWindows.values().next().value);
        }
        const base = text.indexOf(excerpt);
        if (base < 0 || text.indexOf(excerpt, base + 1) >= 0) return 0;
        // A forced path can fail around an omission. Its unconstrained decode
        // can still verify words against neighbors already timed on the page.
        if (localItalian && result.heard?.length) {
          const known = cues.filter(c => confirmedCue(c) && c.offset >= base && c.endOffset <= base + excerpt.length)
            .map(c => ({...c, offset:c.offset-base, endOffset:c.endOffset-base, confidence:c.confidence ?? 1}));
          const clips = [...(audiobook.recognizedClips ?? [])];
          const stream = continuousPreviews.get(audiobook.id) ?? audiobook.continuousTranscript ?? audiobook.transcript;
          if (stream?.length) {
            const from = Math.max(0,lastStartedIndex(stream,center-18));
            const to = lastStartedIndex(stream,center+18)+1;
            if (to>from) clips.push({origin:0,result:{segments:stream.slice(from,to)}});
          }
          const literal = verifyItalianReadings(excerpt, known, result.heard);
          const paths = (link.repairWindows ?? []).filter(w=>w.ctc).flatMap(w=>w.cues ?? [])
            .filter(c=>c.offset>=base && c.endOffset<=base+excerpt.length && Math.abs(c.start-center)<18)
            .map(c=>({...c,offset:c.offset-base,endOffset:c.endOffset-base}));
          paths.push(...(result.cues ?? []));
          paths.sort((a,b)=>(a.confidence??0)-(b.confidence??0));
          const variants = scoredNarrationVariants(excerpt, literal, paths, result.heard, clips);
          // When independent decoding hears the printed word too, the local
          // acoustic onset can refine an existing coarse Whisper timestamp.
          const knownByOffset = new Map(known.map(c=>[c.offset,c]));
          const precise = (result.cues ?? []).filter(c=>{
            const old = knownByOffset.get(c.offset);
            if (!old || old.acousticRefined || old.scoredNarration || c.confidence<.85) return false;
            const delta = Math.abs(old.start-c.start);
            const spelling = excerpt.slice(c.offset,c.endOffset).normalize('NFKC').toLowerCase();
            return delta>=.08 && delta<=.9 && result.heard.some(w=>w.confidence>=.85 &&
              w.word.normalize('NFKC').toLowerCase()===spelling && Math.abs(w.start-c.start)<=.10 && Math.abs(w.end-c.end)<=.15);
          });
          // Use the unconstrained acoustic reading when it locates the same
          // passage independently. It can time exact words the forced path missed.
          const free = createTimedWordAligner(excerpt)([{words:result.heard.map(w=>({...w,text:w.word}))}]);
          const heardAt = new Map(result.heard.map(w=>[w.start,w]));
          const reliable = free.filter(c=>!c.estimated && heardAt.get(c.start)?.confidence>=.85);
          const witnesses = reliable.filter(c=>{
            const old=knownByOffset.get(c.offset);
            return old && Math.abs(old.start-c.start)<1 && c.word.length>=3;
          });
          if (witnesses.length>=3) for (const c of reliable) {
            const old=knownByOffset.get(c.offset);
            if (old && (old.acousticRefined || old.scoredNarration || Math.abs(old.start-c.start)>.9 ||
              Math.abs(old.start-c.start)<.06)) continue;
            if (!precise.some(item=>item.offset===c.offset)) precise.push({...c,confidence:heardAt.get(c.start).confidence});
          }
          const additions = [...literal, ...variants]
            .map(c => ({...c, word:excerpt.slice(c.offset,c.endOffset).normalize('NFKC').toLowerCase(),
              offset:c.offset+base, endOffset:c.endOffset+base})).filter(addsConfirmedWord);
          if (precise.length>=3) for (const c of precise) additions.push({...c, acousticRefined:true,
            word:excerpt.slice(c.offset,c.endOffset).normalize('NFKC').toLowerCase(), offset:c.offset+base,endOffset:c.endOffset+base});
          const heard=result.heard;
          const firstCue=Math.max(0,lastStartedIndex(cues,heard[0].start-1));
          const lastCue=lastStartedIndex(cues,heard.at(-1).end+1);
          const nearby=cues.slice(firstCue,lastCue+1).filter(confirmedCue);
          if (nearby.length>=3) {
            const firstWord=Math.max(0,lastStartedIndex(scriptWords,nearby[0].offset,w=>w.offset));
            const lastWord=lastStartedIndex(scriptWords,nearby.at(-1).endOffset,w=>w.offset);
            const previous=new Map(nearby.map(c=>[c.offset,c]));
            for (const c of acousticPassage(scriptWords.slice(firstWord,lastWord+1),heard,nearby)) {
              const old=previous.get(c.offset);
              if (old?.scoredNarration || (old?.acousticRefined && Math.abs(old.start-c.start)<.04)) continue;
              if (!additions.some(item=>item.offset===c.offset)) additions.push(c);
            }
          }
          const absent = verifiedOmissions(excerpt, known, result.heard, clips)
            .map(item => ({...item, offset:item.offset+base, endOffset:item.endOffset+base}))
            .filter(item => !omissionAt(item.offset) && !additions.some(c => c.offset === item.offset));
          if ((additions.length || absent.length) && active === state && books.includes(audiobook) && audiobook.ebookLink === link) {
            const previous = audiobook.ebookLink;
            const revision = {...previous, omissions:[...(previous.omissions ?? []), ...absent],
              repairWindows: additions.length ? [...(previous.repairWindows ?? []), {ctc:true, refined:true, cues:additions}] : previous.repairWindows};
            audiobook.ebookLink = revision;
            try { await saveBook(audiobook); }
            catch (error) { if (audiobook.ebookLink === revision) audiobook.ebookLink = previous; throw error; }
            refreshTimings();
            const added = additions.filter(c => !addsConfirmedWord(c)).length;
            if (added || absent.length) return added + absent.length;
          }
        }
        if (!result.cues?.length || Math.abs(result.cues[0].start - (center - 4.5)) > (localItalian ? 10 : 6)
          || Math.abs(result.cues.at(-1).end - (center + 4.5)) > (localItalian ? 10 : 6)) return false;
        if (localItalian) result.cues = verifyItalianReadings(excerpt, result.cues, result.heard);
        const measured = result.cues.map(cue => ({
          ...cue, word: excerpt.slice(cue.offset, cue.endOffset).normalize('NFKC').toLowerCase(),
          offset: base + cue.offset, endOffset: base + cue.endOffset,
        }));
        const corroborated = localItalian ? corroborateAcousticWords([{cues: measured}], audiobook.recognizedClips ?? []) : [];
        const newWords = [...measured, ...corroborated].filter(addsConfirmedWord);
        if (!newWords.length) return 0;
        if (localItalian) {
          const overlap = result.cues.filter(c => c.confidence >= .7).flatMap(c => {
            const offset = base + c.offset;
            const known = cues[lastStartedIndex(cues, offset, cue => cue.offset)];
            return confirmedCue(known) && known.offset === offset ? [Math.abs(known.start-c.start)] : [];
          }).sort((a,b)=>a-b);
          if (overlap.length >= 2 && overlap[overlap.length >> 1] > 1.5) return 0;
        }
        await importCtcTiming(audiobook, result, text, true);
        refreshTimings();
        return newWords.filter(word => !addsConfirmedWord(word)).length;
      }
    } finally { bridge.discardCtc(id); }
    return false;
  }

  async function checkNarration(live) {
    if (checkingNarration || tapProbe || waitingForPower) return false;
    const requested = typeof live === 'object' && live?.preparation === true ? live : undefined;
    const ahead = requested || (typeof live === "number" && Number.isFinite(live));
    const background = ahead || live === "automatic";
    const capture = live === "automatic" || live === true;
    if (capture && audioElement.paused) { notice('Start playback before checking live narration.', false, 2500); return; }
    const center = requested?.center ?? (ahead ? live : audioElement.currentTime);
    const run = background ? new AbortController() : timingWork;
    const abortRun = () => run.abort();
    if (background) {
      liveCheck = run;
      timingWork.signal.addEventListener('abort', abortRun, { once: true });
    }
    const id = crypto.randomUUID();
    const reference = audiobook.folderFile;
    const originalLink = audiobook.ebookLink;
    const clock = Math.max(0, Math.floor(center));
    const timestamp = `${Math.floor(clock / 60)}:${String(clock % 60).padStart(2, '0')}`;
    const place = requested?.page === undefined ? timestamp : `Page ${requested.page + 1} · ${timestamp}`;
    function showStage(percent, busy = true) {
      if (!background || run.signal.aborted) return;
      clearTimeout(clearNarrationStatus);
      narrationStatus = { percent: requested?.coverage ?? percent, place, center, busy };
      renderNarrationStatus();
      if (!busy) clearNarrationStatus = setTimeout(() => {
        if (!audioElement.paused) { narrationStatus = undefined; renderNarrationStatus(); }
      }, 5500);
    }
    showStage(0);
    checkingNarration = true;
    try {
      run.signal.throwIfAborted();
      const blob = reference ? undefined : (await openFiles(audiobook.id))?.files?.[0];
      if (!reference && !blob) throw new Error('Audiobook file is unavailable.');
      if (requested?.auditClock) {
        const cue = cues[Math.max(0, lastStartedIndex(cues, center))];
        const excerpt = text.slice(cue?.offset ?? 0, (cue?.offset ?? 0) + 180);
        const heard = await decodeProbe(center, excerpt, run.signal);
        run.signal.throwIfAborted();
        keepLocated(locateDecodedPassage(heard, alignScript));
        return;
      }
      if (localItalian && reference && Number.isFinite(requested?.word)) {
        const index = lastStartedIndex(cues,requested.word,c=>c.offset);
        const first = cues[index], last = cues[index+1];
        if (first && last && last.start-first.end>18 && requested.word>=first.endOffset) {
          const found = await locatePrintedWord(speech.wordAt(requested.word),center,run.signal);
          if (found && !found.estimated) { showStage(100,false); return; }
        }
      }
      if (ahead && localItalian && reference && (requested?.excerpt || requested?.seekWindow) &&
          await tryAheadCtc(center, reference, run.signal, requested.excerpt, requested.seekBucket)) {
        showStage(100, false);
        return;
      }
      if (requested?.acousticOnly) return;
      const language = (settings.language || '').toLowerCase();
      let opening = capture ? await playbackAudioWindow(audioElement, run.signal) : undefined;
      if (!capture && center < 400 && /\.mp3$/i.test(audiobook.filename) && globalThis.OfflineAudioContext) {
        try { opening = await openingAudioWindow(playback.url, center, run.signal, openingCache); }
        catch { run.signal.throwIfAborted(); }
      }
      // A retry may have new ebook anchors even though the speech input is
      // identical. Reuse the recognizer output, then match it to the book again.
      let clipKey;
      if (opening && ahead && crypto.subtle) {
        const digest = await crypto.subtle.digest('SHA-256', await opening.blob.arrayBuffer());
        clipKey = ['whisper-window-v1', language, Math.round((center - opening.start) * 1000),
          Array.from(new Uint8Array(digest), x => x.toString(16).padStart(2, '0')).join('')].join('/');
      }
      const cached = clipKey && audiobook.recognizedClips?.find(clip => clip.key === clipKey);
      let result = cached?.result;
      if (!result && jobs.size) {
        if (!ahead || audiobook.continuousTranscription !== 'running') return;
        result = await transcribePriorityClip(audiobook.id, id, center, opening?.blob, run.signal);
        if (!result) return false;
      }
      result ??= await transcribeOnDevice(id, opening?.blob ?? blob, language, repairBackend,
        percent => showStage(10 + Math.round(.6 * Math.max(0, Math.min(100, Number(percent) || 0)))),
        run.signal, false, opening ? {center: center - opening.start, seconds: 24}
          : { center, seconds: 24, document: reference, bookId: reference ? undefined : windowInputKey });
      run.signal.throwIfAborted();
      if (originalLink !== audiobook.ebookLink) return;
      if (clipKey && (!cached || cached.origin !== opening.start) && books.includes(audiobook)) {
        audiobook.recognizedClips = [...(audiobook.recognizedClips ?? []).filter(clip => clip.key !== clipKey).slice(-47), {key: clipKey, origin: opening.start, result}];
        retainCorroboration((originalLink.repairWindows ?? []).filter(window => window.ctc), audiobook.recognizedClips);
        await saveBook(audiobook);
        run.signal.throwIfAborted();
        if (originalLink !== audiobook.ebookLink) return;
        rebuild();
      }
      showStage(75);
      const segments = normalizeTranscript(result);
      const exact = orderedCues(alignScript(segments));
      const guided = (capture || ahead) && exact.length < 24 ? guideNarration(text, segments, scriptWords) : [];
      let recognized = guided.length > exact.length ? guided : exact;
      const evidence = verifyNarrationWindow(text, segments, recognized);
      const partial = !evidence || evidence.errorRate > .25;
      if (partial) recognized = exactNarrationRuns(text, exact, segments);
      if (partial && !recognized.length) {
        const description = evidence
          ? `Speech and ebook differ in this clip (${Math.round(evidence.errorRate * 100)}% word error).`
          : 'Too little matching speech to verify this clip.';
        throw new Error(description);
      }
      const playbackCues = (originalLink.repairWindows ?? []).filter(window => window.live).flatMap(window => window.cues);
      const measured = ahead ? playbackCues : transcriptCues;
      const correction = opening?.start ?? calibrateWindow(recognized, measured);
      const verified = recognized.map(cue => ({ ...cue, start: cue.start + correction, end: cue.end + correction }))
        .filter(cue => cue.start >= 0);
      const pauses = (result.pauses ?? []).map(([start, end]) => [start + correction, end + correction]);
      const first = verified[0];
      const last = verified.at(-1);
      if (!first || (partial ? last.end < center - 12 || first.start > center + 12 :
        verified.length < 12 || center < first.start - (capture ? 10 : 4) || center > last.end + 4))
        throw new Error('Could not confirm the passage at this position.');
      if (ahead) {
        const previous = cues[lastStartedIndex(cues, first.start - 18)];
        const following = cues[lastStartedIndex(cues, last.end + 18) + 1];
        if ((previous && previous.offset >= first.offset) || (following && following.offset <= last.offset))
          throw new Error('Ahead sample disagrees with nearby timing.');
      }
      const anchors = cues.filter(confirmedCue);
      const newWords = ahead ? mergeTimingEvidence(anchors, verified.filter(confirmedCue)).filter(addsConfirmedWord)
        : verified.filter(addsConfirmedWord);
      if (background && !newWords.length) throw new Error('This clip added no confirmed words.');
      const revision = { ...originalLink, repairWindows: [...(originalLink.repairWindows ?? []),
        { cues: ahead ? newWords : verified, fillOnly: Boolean(ahead), refined: true, pauses, live: capture }] };
      audiobook.ebookLink = revision;
      try { await saveBook(audiobook); }
      catch (error) { if (audiobook.ebookLink === revision) audiobook.ebookLink = originalLink; throw error; }
      sync();
      const added = newWords.filter(word => !addsConfirmedWord(word)).length;
      if (background && !added) throw new Error('No new timings survived the merge.');
      showStage(100, false);
      if (ahead) tryLive = false;
      weakChecks.delete(checkBucket(center));
      if (!background) notice('Timing refined for this passage.', false, 2200);
    } catch (error) {
      if (background && !run.signal.aborted) console.info("Narration repair", Math.round(center), error.message);
      if (ahead && canCtc && !localItalian && reference && !run.signal.aborted && performance.now() >= ctcRetryAt) {
        showStage(85);
        ctcRetryAt = performance.now() + 8000;
        const added = await tryAheadCtc(center, reference, run.signal, requested?.excerpt).catch(() => 0);
        if (added) {
          showStage(100, false);
          return;
        }
      }
      showStage(undefined, false);
      if (ahead && !run.signal.aborted && error.name !== "AbortError") {
        weakChecks.set(checkBucket(center), performance.now() + 90000);
        if (weakChecks.size > 64) weakChecks.delete(weakChecks.keys().next().value);
        tryLive = true;
      }
      if (!background && !run.signal.aborted && error.name !== "AbortError") report(error);
      if (run.signal.aborted || error.name === 'AbortError') return false;
    } finally {
      if (!run.signal.aborted && narrationStatus?.busy) {
        narrationStatus = undefined;
        renderNarrationStatus();
      }
      if (background) {
        timingWork.signal.removeEventListener('abort', abortRun);
        liveCheck = undefined;
      }
      window.AndroidWhisper.discard(id);
      if (timingWork.signal.aborted) window.AndroidWhisper.releaseWindowInput?.(windowInputKey);
      checkingNarration = false;
    }
  }

  function rebuild() {
    link = audiobook.ebookLink;
    const currentTranscript = audiobook.transcript?.length ? audiobook.transcript : link?.sampledTranscript;
    if (!alignScript) {
      starts = [];
      let length = 0;
      const sections = (pdfSections || state.pages).map((_, index) => {
        const section = pdfSections?.[index] ?? sectionText(state, index) ?? '';
        starts.push(length);
        length += section.length + 2;
        return section;
      });
      text = sections.join('\n\n');
      localItalian = italianPack && (settings.language === 'it' ||
        (!settings.language && new Set(text.slice(0,30000).toLowerCase().match(/\b(?:della|delle|degli|nella|nello|anche|quella|questo|sono|come|perché)\b/gu)).size >= 5));
      scriptWords = narrationTokens(text);
      alignScript = createTimedWordAligner(text, 0, text.length, scriptWords);
      transcriptCues = undefined;
      previewCues = [];
      previewCursor = 0;
    }
    if (!transcriptCues || currentTranscript !== transcript) transcriptCues = alignScript(currentTranscript);
    transcript = currentTranscript;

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
    const stream = continuousPreviews.get(audiobook.id) ?? audiobook.continuousTranscript ?? (audiobook.transcriptComplete ? audiobook.transcript : undefined);
    if (stream?.length > previewCursor) {
      // Completed transcripts are normalized at import. Reuse the same
      // alignment for sequential verification instead of decoding every
      // word into a second set of objects when reopening a finished book.
      const complete = previewCursor === 0 && stream === currentTranscript;
      const batch = complete ? stream : normalizeTranscript({segments:stream.slice(Math.max(0, previewCursor-3))});
      const matched = orderedCues(complete ? transcriptCues : alignScript(batch));
      previewCues = mergeTimingEvidence(previewCues, sequentialNarrationWords(text, matched, batch));
      previewCursor = stream.length;
    }
    const onClock = cue => consistentWithNarration(cue, previewCues);
    const windows = (link?.repairWindows ?? []).map(window => ({
      ...window,
      cues: window.cues.filter(cue =>
        text.slice(cue.offset, cue.endOffset).normalize('NFKC').toLowerCase() === cue.word),
    })).filter(window => window.cues.length);
    // File-extracted audio windows can use a different clock from playback.
    // Reconcile older saved windows as well as newly completed repairs.
    const playbackEvidence = windows.filter(window => window.live || window.ctc)
      .flatMap(window => window.cues.filter(confirmedCue));
    for (const window of windows) {
      if (window.fillOnly || window.live || window.ctc || !playbackEvidence.length) continue;
      const shift = calibrateWindow(window.cues, playbackEvidence, 30);
      if (!shift) continue;
      window.cues = window.cues.map(cue => ({ ...cue, start: cue.start + shift, end: cue.end + shift }));
      window.pauses = (window.pauses ?? []).map(([start, end]) => [start + shift, end + shift]);
    }
    // Older builds stored overlapping windows. Prefer playback-clock evidence,
    // then the most recent refinement, and discard contradictory older cues.
    const timingPriority = window => window.ctc ? 2 : Number(Boolean(window.live));
    const preferred = windows.filter(window => !window.fillOnly).reverse().sort((a, b) => timingPriority(b) - timingPriority(a));
    // Later forced paths may overlap better free-decode boundaries. Reserve
    // corroborated acoustic onsets first, including older persisted windows.
    const refinedByOffset = new Map();
    for (const window of windows) if (window.ctc) for (const cue of window.cues) {
      if (cue.acousticRefined && confirmedCue(cue) && onClock(cue)) refinedByOffset.set(cue.offset, cue);
    }
    let repaired = orderedCues(refinedByOffset.values());
    for (const window of preferred) repaired = mergeTimingEvidence(repaired, window.cues.filter(c => confirmedCue(c) && onClock(c)));
    const acousticWindows = windows.filter(window => window.ctc);
    repaired = mergeTimingEvidence(repaired, corroborateAcousticWords(acousticWindows, audiobook.recognizedClips ?? []).filter(onClock));
    const acoustic = acousticWindows.flatMap(window => window.cues);
    const manual = (link?.spokenWordCorrections ?? []).filter(cue =>
      compatibleWordCorrection(text, cue, acoustic) &&
      text.slice(cue.offset, cue.endOffset).normalize('NFKC').toLowerCase() === cue.word);
    const acousticOffsets = new Set(acoustic.filter(c=>confirmedCue(c) && onClock(c)).map(c=>c.offset));
    // Replace old matches inside freshly verified audio or ebook spans.
    const located = orderedCues(windows.filter(w=>w.located).flatMap(w=>w.cues));
    locatedCues = located;
    const baseline = transcriptCues.filter(c => confirmedCue(c) && onClock(c));
    for (const cue of stored) if (confirmedCue(cue) && onClock(cue)) baseline.push(cue);
    let measured = mergeTimingEvidence(mergeTimingEvidence(orderedCues(manual),located),
      mergeTimingEvidence(repaired, mergeTimingEvidence(previewCues, baseline)));
    for (const window of windows) {
      if (window.fillOnly) measured = mergeTimingEvidence(measured, window.cues.filter(c => confirmedCue(c) && onClock(c)));
    }
    speech = narrationClock(text, undefined, measured, scriptWords);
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
      if (!cue.estimated || !onClock(cue)) return false;
      const index = lastStartedIndex(measured, cue.start);
      const before = measured[index];
      const after = measured[index + 1];
      if (before && after) return false;
      if ((before && cue.offset <= before.offset) || (after && cue.offset >= after.offset)) return false;
      return (!before || cue.start - before.end > 2) && (!after || after.start - cue.end > 2);
    });
    cues = extra.length ? orderedCues([...measured, ...extra]) : measured;
    measuredOnsets = new Map();
    for (const cue of measured) if (acousticOffsets.has(cue.offset)) measuredOnsets.set(cue.offset, cue.start);
    for (const cue of manual) measuredOnsets.set(cue.offset, cue.start);
    omissions = (link?.omissions ?? []).filter(item => {
      if (text.slice(item.offset,item.endOffset) !== item.word) return false;
      const cue = cues[lastStartedIndex(cues,item.offset,c => c.offset)];
      return !(confirmedCue(cue) && cue.endOffset >= item.endOffset);
    }).sort((a,b) => a.offset-b.offset);
    silence = narrationPauses(windows);
    if (!tapProbe) clearHighlight();
    clearConfidence();
  }
  state.refreshFollowText = () => { alignScript = undefined; rebuild(); };
  state.refreshTranscriptionProgress = book => { if (book === audiobook) renderNarrationStatus(); };
  state.updateContinuousNarration = book => {
    if (book !== audiobook || active !== state) return;
    rebuild();
    sync();
    if (!audioElement.paused) nextLiveCheck = Math.min(nextLiveCheck, audioElement.currentTime + 1);
  };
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
    globalThis.CSS?.highlights?.delete('timing-omitted-text');
    globalThis.CSS?.highlights?.delete('timing-variant-text');
    confidencePage = undefined;
  }

  function confirmedCue(cue) {
    return cue && !cue.estimated && (cue.corroborated || (cue.confidence ?? 1) >= .7);
  }

  function renderNarrationStatus() {
    const badge = $('linked-preparation');
    if (!badge || active !== state || playback?.book !== audiobook) return;
    const status = narrationStatus;
    const paused = audioElement.paused;
    const nearby = status && performance.now() >= showProgressAfter &&
      Math.abs(status.center - audioElement.currentTime) <= 30;
    const whole = audioProgress.get(audiobook.id);
    const hidden = !canPrepare || (!waitingForPower && !tapProbe && !whole && !status?.busy && !paused && !nearby);
    if (badge.hidden !== hidden) badge.hidden = hidden;
    if (badge.hidden) return;
    let stage = 'Transcript';
    if (waitingForPower) stage = audiobook.transcriptionPaused ? 'Paused' : 'Low battery';
    else if (whole) stage = whole.stage || 'Transcribing';
    else if (audiobook.transcriptComplete) stage = 'Transcribed';
    else if (audiobook.continuousTranscription === 'failed') stage = 'Failed';
    else if (audiobook.continuousTranscription === 'stopped') stage = 'Stopped';
    else if (tapProbe || status?.busy) stage = 'Aligning';
    if (badge.dataset.power !== String(lowBattery)) badge.dataset.power = String(lowBattery);
    const {label, percent} = audioProgressDisplay(audiobook, whole);
    const caption = badge.querySelector('.transcribe-label span');
    if (caption.textContent !== stage) caption.textContent = stage;
    const value = badge.querySelector('output');
    if (value.textContent !== label) {
      value.textContent = label;
      badge.style.setProperty('--transcribed', percent + '%');
    }
    const title = stage + ' · ' + label;
    if (badge.title !== title) {
      badge.title = title;
      if (window.AndroidMaterial) publishAudio();
    }
    const busy = String(!waitingForPower && Boolean(tapProbe || status?.busy || whole));
    if (badge.dataset.busy !== busy) badge.dataset.busy = busy;
  }

  function addsConfirmedWord(cue) {
    if (!confirmedCue(cue)) return false;
    const previous = cues[lastStartedIndex(cues, cue.offset, word => word.offset)];
    return !confirmedCue(previous) || previous.endOffset < cue.endOffset;
  }

  function covered(word, cue) {
    return (confirmedCue(cue) && cue.endOffset >= word.endOffset) || omissionAt(word.offset);
  }

  function hasUnverifiedWord(first, end) {
    const start = Math.max(0, lastStartedIndex(scriptWords, first, w => w.offset));
    for (let i = start; i < scriptWords.length && scriptWords[i].offset < end; i++) {
      const word = scriptWords[i];
      if (word.offset >= first && !covered(word, cues[lastStartedIndex(cues, word.offset, c => c.offset)])) return true;
    }
    return false;
  }

  function timingAtOffset(offset) {
    const index = lastStartedIndex(cues, offset, cue => cue.offset);
    const before = cues[index];
    if (before && offset < before.endOffset) return before.start;
    const after = cues[index + 1];
    return estimateNarrationGap(speech, before, after, speech.unitsAt(offset), 'time', silence);
  }

  function preparationPlan(attempted, lead = 0) {
    const currentTime = audioElement.currentTime;
    const reading = browsing && audioElement.paused;
    const fragment = state.displayPages?.[displayIndex(state)];
    const visibleStart = starts[fragment?.section ?? state.book.page] + (fragment?.start ?? 0);
    const spoken = reading ? visibleStart : offsetAtTime(currentTime) ?? visibleStart;
    if (!sentenceSegmenter || !Number.isFinite(spoken)) return { missing: undefined };
    const firstSection = lastStartedIndex(starts, spoken, value => value);
    const firstPage = displayFor(state, firstSection, spoken - starts[firstSection]);
    const stopPage = firstPage + 4;
    const boundary = state.displayPages?.[stopPage];
    const end = boundary ? starts[boundary.section] + boundary.start
      : state.displayPages ? text.length : starts[stopPage] ?? text.length;
    let missing = 0;
    let total = 0;
    let pendingPage;
    const candidates = [];
    // The script already contains the same word boundaries. Start at the
    // playback position, even when the chapter runs to hundreds of pages.
    let section = firstSection;
    let at = lastStartedIndex(cues, spoken, c => c.offset);
    const start = Math.max(0, lastStartedIndex(scriptWords, spoken, w => w.offset));
    for (let i = start; i < scriptWords.length && scriptWords[i].offset < end; i++) {
      const token = scriptWords[i];
      const word = token.offset;
      if (word < spoken) continue;
      total++;
      while (cues[at + 1]?.offset <= word) at++;
      if (covered(token, cues[at])) continue;
      missing++;
      while (starts[section + 1] <= word) section++;
      const page = displayFor(state, section, word - starts[section]);
      pendingPage ??= page;
      let center = timingAtOffset(word);
      // A pause or overlap may prevent interpolation. This fallback center
      // locates a clip for inference and is never used as a word timestamp.
      if (!Number.isFinite(center)) {
        const before = cues[at], after = cues[at + 1];
        if (localItalian) center = narrationProbeCenter(speech, before, after, word);
        if (!Number.isFinite(center) && confirmedCue(before) && confirmedCue(after) && Math.abs(after.start - before.end) < 20) {
          center = (before.end + after.start) / 2;
        }
      }
      candidates.push({word, page, center});
    }
    let target;
    const earliest = reading ? 0 : currentTime + lead - (lead ? 0 : 6);
    const eligible = lead ? candidates.filter(candidate =>
      performance.now() >= (weakChecks.get(checkBucket(candidate.center)) ?? 0)) : candidates;
    let selected = choosePreparationProbe(eligible, attempted, earliest);
    const acousticOnly = !selected && !lead && localItalian;
    if (acousticOnly) selected = candidates.find(candidate => Number.isFinite(candidate.center) &&
      candidate.center >= earliest && !focusedAttempts.has(candidate.word));
    if (selected) {
      const {word, page, center} = selected;
      const neighborhood = [...text.slice(Math.max(0, word - 170), word + 171)
        .matchAll(/[\p{L}\p{N}\p{M}]+(?:['’\-][\p{L}\p{N}\p{M}]+)*/gu)];
      const baseOffset = Math.max(0, word - 170);
      const pivot = neighborhood.findIndex(token => baseOffset + token.index + token[0].length > word);
      const radius = localItalian && !acousticOnly ? 12 : 6;
      const left = neighborhood[Math.max(1, pivot - radius)];
      const right = neighborhood[Math.min(neighborhood.length - 2, pivot + radius)];
      const excerpt = left && right ? text.slice(baseOffset + left.index,
        baseOffset + right.index + right[0].length) : undefined;
      target = { center, preparation: true, excerpt, page, word, acousticOnly, playing: lead > 0, coverage: total ? Math.floor(100 * (total-missing) / total) : undefined };
    }
    const rate = speech.rateAt?.(currentTime) ?? speech.unitsPerSecond;
    const secondsOfText = rate > 0 ? (speech.unitsAt(end) - speech.unitsAt(spoken)) / rate : total / 2;
    const needsClockProbe = !localItalian || !candidates.length || candidates.some(word => !Number.isFinite(word.center));
    return { total, missing, target, pendingPage, secondsOfText, needsClockProbe,
      percent: total ? Math.floor(100 * (total - missing) / total) : undefined };
  }

  let preparing = false;
  state.cancelWordProbe = () => {
    tapProbe?.abort();
    tapProbe = undefined;
  };

  function prioritizeTranscription() {
    if (!canPrepare || waitingForPower || audiobook.transcriptComplete) return;
    // The native worker runs one full book at a time. Yield other books
    // without losing their checkpoints or holding up playback.
    for (const other of books) if (other !== audiobook && jobs.has(other.id) && other.continuousTranscription === 'running') {
      other.continuousTranscription = 'yielding';
      activity.stop(other.id);
    }
    if (!jobs.has(audiobook.id) && ['failed','running','deferred'].includes(audiobook.continuousTranscription)) {
      delete audiobook.continuousTranscription;
    }
    if (!checkingNarration) beginContinuousTranscription();
  }
  let preparationTimer;
  let preparationPosition;
  const preparationAttempts = [];
  const focusedAttempts = new Set();
  function seekWindowTarget(position,coverage) {
    if (!checkSeekWindow || !localItalian) return;
    checkSeekWindow=false;
    const bucket=checkBucket(position);
    if (checkedSeekWindows.has(bucket)) return;
    return {center:position+4.5,preparation:true,acousticOnly:true,seekWindow:true,seekBucket:bucket,
      playing:!audioElement.paused,page:displayIndex(state),coverage};
  }
  function schedulePreparation(delay = 350) {
    if (tapProbe || waitingForPower || preparationTimer !== undefined || preparing || !canPrepare || !following ||
      !audioElement.paused || audioElement.seeking || state.paginating ||
      active !== state || playback?.book !== audiobook) return;
    preparationTimer = setTimeout(() => {
      preparationTimer = undefined;
      prepareNextPage().catch(report);
    }, delay);
  }

  async function prepareNextPage() {
    if (tapProbe || waitingForPower || preparing || active !== state || playback?.book !== audiobook || !audioElement.paused
      || audioElement.seeking || state.paginating || !following || !canPrepare) return;
    refreshTimings();
    if (!checkingNarration) beginContinuousTranscription();
    const position = audioElement.currentTime;
    if (preparationPosition !== position) {
      preparationPosition = position;
      focusedAttempts.clear();
      preparationAttempts.length = 0;
    }
    const plan = preparationPlan(preparationAttempts);
    const { missing, pendingPage } = plan;
    let target = (!checkingNarration && seekWindowTarget(position,plan.percent)) || plan.target;
    if (!target && missing !== 0 && plan.needsClockProbe !== false) {
      // Missing timings can leave no text-to-audio estimate. Read the next
      // short windows from the playback clock and let Whisper locate the text.
      const fragment = state.displayPages?.[displayIndex(state)];
      const readingTime = browsing && timingAtOffset(starts[fragment?.section ?? state.book.page] + (fragment?.start ?? 0));
      const center = nextPreparationProbe(Number.isFinite(readingTime) ? readingTime : position, audioElement.duration, plan.secondsOfText, preparationAttempts);
      if (center !== undefined) target = { center, preparation: true, page: pendingPage ?? displayIndex(state) };
    }
    if ((missing === 0 && !target?.seekWindow) || !target) {
      if (!checkingNarration) {
        narrationStatus = { percent: plan.percent, place: `Page ${displayIndex(state) + 1}`,
          center: position, busy: false };
        renderNarrationStatus();
      }
      return;
    }
    if (checkingNarration || (jobs.has(audiobook.id) && audiobook.continuousTranscription !== 'running') || alignmentJobs.has(audiobook.id)) {
      schedulePreparation();
      return;
    }
    if (target.acousticOnly) focusedAttempts.add(target.word);
    else preparationAttempts.push(target.center);
    preparing = true;
    try {
      const accepted = await checkNarration({ ...target, coverage: plan.percent });
      if (accepted === false) {
        if (target.acousticOnly) focusedAttempts.delete(target.word);
        else if (preparationAttempts.at(-1) === target.center) preparationAttempts.pop();
      }
    } finally { preparing = false; }
    if (active !== state || !audioElement.paused) return;
    schedulePreparation(localItalian ? 150 : 1800);
    sync();
  }

  function paintConfidence() {
    if (!sentenceSegmenter || !globalThis.Highlight || !CSS.highlights || pdfSections) return;
    if (confidencePage === state.pageTicket) return;
    const elements = [...$('reader-body').querySelectorAll('.surface .page-text')];
    clearConfidence();
    confidencePage = state.pageTicket;
    const confirmedWords = new Highlight();
    confirmedWords.priority = 1;
    const estimates = new Highlight();
    const unavailable = new Highlight();
    const omitted = new Highlight();
    omitted.priority = 2;
    const variants = new Highlight();
    variants.priority = 2;
    for (const [i, element] of elements.entries()) {
      const fragment = state.displayPages?.[displayIndex(state) + i];
      const section = fragment?.section ?? state.book.page + i;
      const sectionStart = starts[section];
      if (!Number.isFinite(sectionStart)) continue;
      const pageStart = sectionStart + (fragment?.start ?? 0);
      const pageEnd = pageStart + element.textContent.length;
      const wholeSection = text.slice(sectionStart, starts[section + 1] ?? text.length);
      const offsets = offsetsFor(element);
      for (let n=Math.max(0,lastStartedIndex(cues,pageStart,c=>c.offset)); n<cues.length && cues[n].offset<pageEnd; n++) {
        const cue=cues[n];
        if (!cue.scoredNarration || cue.endOffset<=pageStart) continue;
        const range=offsets.range(Math.max(pageStart,cue.offset)-pageStart,Math.min(pageEnd,cue.endOffset)-pageStart);
        if (range) variants.add(range);
      }
      for (const item of omissions) {
        if (item.offset >= pageEnd) break;
        if (item.offset < pageStart || item.endOffset > pageEnd) continue;
        const range = offsets.range(item.offset-pageStart, item.endOffset-pageStart);
        if (range) omitted.add(range);
      }
      for (const { index, segment } of sentenceSegmenter.segment(wholeSection)) {
        const first = sectionStart + index;
        const last = first + segment.length;
        if (last <= pageStart) continue;
        if (first >= pageEnd) break;
        if (!hasUnverifiedWord(first, last)) continue;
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
    CSS.highlights.set('timing-omitted-text', omitted);
    CSS.highlights.set('timing-variant-text', variants);
  }

  function highlight(word, section, page, estimated = false) {
    const second = page !== displayIndex(state);
    const surface = $('reader-body').querySelector(second ? '.spread-preview' : '.surface');
    const name = estimated || !confirmedCue(word) ? 'estimated-spoken-word' : 'spoken-word';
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
    const range = element && offsetsFor(element).range(relative - start, end - start);
    if (range && globalThis.Highlight && CSS.highlights) {
      const current = new Highlight(range);
      current.priority = 2;
      CSS.highlights.set(name, current);
      highlighted = { word, surface, name };
    }
  }

  function playAt(time, confirmed) {
    if (playback?.book !== audiobook) return;
    setBrowsing(false);
    if (confirmed) showProgressAfter = performance.now() + 5000;
    pendingSeek = { book: audiobook, time };
    if (audioElement.readyState) seekPendingAudio();
    startAudioPlayback().catch(report);
  }

  function sync() {
    renderNarrationStatus();
    syncPosition();
  }

  function syncPosition() {
    // Keep the requested word visible while resolving an unmeasured gap.
    // The old playback clock still points at the previous passage.
    if (tapProbe) return;
    refreshTimings();
    if (active !== state || playback?.book !== audiobook || audioElement.seeking || state.paginating ||
        state.turning || state.pinching || state.cancelPendingPage || state.tool !== 'read' || document.querySelector('dialog[open]')) return;
    paintConfidence();
    schedulePreparation();
    const time = audioElement.currentTime;
    let cueIndex = lastStartedIndex(cues, time);
    if (time >= shortWordAttack(cues[cueIndex], cues[cueIndex + 1])) cueIndex++;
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
      if (time === 0 && following && displayIndex(state) > 0 && !browsing && !preparing) {
        gotoDisplayPage(state, 0, undefined, 0, false, true);
      }
      return;
    }
    const estimatedOffset = timed ? undefined : estimateNarrationGap(speech, word, next, time, 'offset', silence, true);
    const inferred = estimatedOffset === undefined ? undefined : omissionAt(estimatedOffset) ? word : speech.wordAt(estimatedOffset);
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
    state.cancelWordProbe();
    refreshTimings();
    const tapped = speech.wordAt(starts[section] + offset);
    if (!tapped) return true;
    const target = tapped.offset;
    const index = lastStartedIndex(cues, target, cue => cue.offset);
    const before = cues[index];
    const after = cues[index + 1];
    if (confirmedCue(before) && target >= before.offset && target < before.endOffset) {
      const onset = measuredOnsets.get(before.offset);
      playAt(Number.isFinite(onset) && Math.abs(onset-before.start)<.9 ? onset : before.start,true);
      // The WebView can deliver seeked several frames later. Keep the tap
      // attached to the selected word until the media clock takes over.
      highlight(before, section, displayFor(state, section, offset));
      return true;
    }
    const units = speech.unitsAt(target);
    const approximate = estimateNarrationGap(speech, before, after, units, 'time', silence, true);
    if (Number.isFinite(approximate) && confirmedCue(before) && confirmedCue(after) &&
        after.start >= before.end && after.start - before.end <= 8 &&
        after.offset - before.endOffset <= 120) {
      // The speaker can pronounce a name that the decoder misses. Reuse its
      // measured neighbors on later taps without decoding the same clip again.
      playAt(approximate,false);
      highlight(tapped, section, displayFor(state, section, offset), true);
      return true;
    }
    const duration = audioElement.duration;
    if (!(duration > 0) || !Number.isFinite(duration)) return true;
    const left = speech.unitsAt(before?.endOffset ?? 0);
    const right = speech.unitsAt(after?.offset ?? text.length);
    const start = before?.end ?? 0;
    const end = after?.start ?? duration;
    // A broad estimate schedules the first decode. It is never stored as a word timestamp.
    const anchors = [before,after].filter(confirmedCue);
    const closest = anchors.sort((a,b) => Math.abs(a.offset-target)-Math.abs(b.offset-target))[0];
    const pace = closest && (speech.rateAt?.(closest.start) || speech.unitsPerSecond);
    const broad = right > left && end > start ? start + (units-left)/(right-left)*(end-start) : audioElement.currentTime;
    const fromAnchor = pace > 0 ? closest.start + (units-speech.unitsAt(closest.offset))/pace : broad;
    const guess = approximate ?? (anchors.length===1 && Math.abs(fromAnchor-closest.start)<360 ? fromAnchor : broad);
    const center = Math.max(0, Math.min(duration-.01, guess));
    if (!canPrepare || waitingForPower) {
      playAt(center,false);
      highlight(tapped, section, displayFor(state, section, offset), true);
      return true;
    }
    const request = tapProbe = new AbortController();
    const signal = AbortSignal.any([request.signal, timingWork.signal, AbortSignal.timeout(120000)]);
    liveCheck?.abort();
    highlight(tapped, section, displayFor(state, section, offset), true);
    renderNarrationStatus();
    locatePrintedWord(tapped,center,signal,!(localItalian && audiobook.folderFile)).then(hit => {
      if (signal.aborted || active !== state || playback?.book !== audiobook) return;
      if (hit) {
        tapProbe = undefined;
        // A short gap fenced by measured speech can start listening. Its words stay grey.
        playAt(hit.start,!hit.estimated);
      } else {
        const i = lastStartedIndex(cues,target,cue=>cue.offset);
        const near = estimateNarrationGap(speech,cues[i],cues[i+1],units,'time',silence,true);
        // Honour the explicit seek without promoting an estimate into karaoke evidence.
        playAt(Math.max(0,Math.min(duration-.01,near ?? center)),false);
      }
    }).catch(error => {
      if (request.signal.aborted || timingWork.signal.aborted || active!==state || playback?.book!==audiobook) return;
      tapProbe = undefined;
      playAt(center,false);
    }).finally(() => {
      if (tapProbe === request) tapProbe = undefined;
      if (active === state) renderNarrationStatus();
    });
    return true;
  };
  state.readingMoved = () => {
    if (following) setBrowsing(true);
    nextLiveCheck = 0;
    preparationPosition = undefined;
    schedulePreparation(80);
  };
  const onSeeking = () => {
    state.cancelWordProbe();
    if (audioElement.currentTime >= 400) openingCache.samples = undefined;
    preparationAttempts.length = 0;
    narrationStatus = undefined;
    clearTimeout(clearNarrationStatus);
    renderNarrationStatus();
    nextLiveCheck = 0;
    buffer.clear();
    plannedPage = undefined;
    checkSeekWindow = true;
    tryLive = false;
    liveCheck?.abort();
    setBrowsing(false);
  };
  // Follow the audio clock independently of the browser's variable
  // timeupdate cadence, which can miss short words under load.
  let frame;
  let lastSync = -Infinity;
  function tick(now) {
    frame = undefined;
    if (audioElement.paused || active !== state) return;
    if (now - lastSync >= 16) { lastSync = now; syncPosition(); }
    refill();
    frame = requestAnimationFrame(tick);
  }
  function refill() {
    if (active !== state || playback?.book !== audiobook || audioElement.paused || state.paginating) return;
    if (plannedPage !== displayIndex(state)) {
      plannedPage = displayIndex(state);
      nextLiveCheck = 0;
    }
    const position = audioElement.currentTime;
    if (openingCache.samples && position >= 400) openingCache.samples = undefined;
    if (!waitingForPower && canPrepare && following && !checkingNarration && !tapProbe && !audioElement.seeking
      && position >= nextLiveCheck && audioElement.readyState >= 3
      && !alignmentJobs.has(audiobook.id) && (!jobs.has(audiobook.id) || audiobook.continuousTranscription === 'running')) {
      beginContinuousTranscription();
      // Pagination supplies the next three page boundaries. Use a time
      // fallback when a boundary is outside the verified timing map.
      const now = performance.now();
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
      const attempts = buffer.attempts(now);
      const plan = preparationPlan(attempts, .5);
      const next = plan.target;
      const current = cues[lastStartedIndex(cues, position)];
      const currentUncertain = !current || current.estimated || position - current.end > 2;
      const eligible = target => now >= (weakChecks.get(checkBucket(target)) ?? 0)
        && attempts.every(previous => Math.abs(previous - target) >= 9);
      const center = next?.center ?? (plan.missing === 0 && !currentUncertain ? undefined :
        narrationAhead(cues, position, audioElement.duration, horizon, 1, eligible) ??
        (currentUncertain || plan.needsClockProbe ? buffer.next(position, audioElement.duration, horizon, eligible) : undefined));
      const seekTarget=seekWindowTarget(position,plan.percent);
      // Walk the audio clock even when the ebook map claims this page is
      // complete. A wrong but plausible cue cannot validate its own timing.
      let auditCenter;
      if (localItalian && audiobook.folderFile) {
        const first = Math.floor(position / 12) * 12 + 6;
        for (let center = first; center <= position + 30 && center < audioElement.duration; center += 12) {
          if (now < (nextAcousticAttempt.get(center) ?? 0)) continue;
          const firstCue = lastStartedIndex(locatedCues, center - 5);
          const lastCue = lastStartedIndex(locatedCues, center + 5);
          if (firstCue >= 0 && lastCue > firstCue &&
              locatedCues[firstCue].end >= center - 7 && locatedCues[lastCue].end >= center + 3 &&
              locatedCues.slice(firstCue + 1, lastCue + 1).every((cue, i) => cue.start - locatedCues[firstCue + i].end < 2)) continue;
          auditCenter = center;
          break;
        }
      }
      if (seekTarget) {
        nextLiveCheck = position + 1;
        checkNarration(seekTarget);
      } else if (center !== undefined) {
        // Fill the next gap as soon as the worker finishes, without gating Play.
        nextLiveCheck = position + 1;
        checkNarration(next ?? { center, preparation: true, playing: true, coverage: plan.percent }).then(accepted => {
          if (accepted !== false && active === state && !audioElement.seeking) buffer.record(center, performance.now());
        }).catch(report);
      } else if (auditCenter !== undefined) {
        nextAcousticAttempt.set(auditCenter, now + 90000);
        if (nextAcousticAttempt.size > 64) nextAcousticAttempt.delete(nextAcousticAttempt.keys().next().value);
        nextLiveCheck = position + 3;
        checkNarration({center:auditCenter, auditClock:true, preparation:true, coverage:plan.percent});
      } else if (tryLive && currentUncertain && !next) {
        tryLive = false;
        nextLiveCheck = position + 3;
        checkNarration("automatic");
      } else {
        nextLiveCheck = position + 4;
      }
    }
  }
  const onPlay = () => {
    nextLiveCheck = 0;
    prioritizeTranscription();
    clearTimeout(preparationTimer);
    preparationTimer = undefined;
    if (narrationStatus && !narrationStatus.busy) narrationStatus = undefined;
    renderNarrationStatus();
    if (frame === undefined) frame = requestAnimationFrame(tick);
  };
  audioElement.addEventListener('play', onPlay);
  audioElement.addEventListener('timeupdate', refill);
  audioElement.addEventListener('pause', sync);
  if (!audioElement.paused) onPlay();
  audioElement.addEventListener('seeking', onSeeking);
  audioElement.addEventListener('seeked', sync);
  audioElement.addEventListener('durationchange', renderNarrationStatus);
  state.syncLinkedPage = sync;
  const control = $('pause-transcription');
  if (control) {
    const resume = () => {
      if (active !== state || audiobook.transcriptionPaused) return;
      if (['deferred','stopped','failed'].includes(audiobook.continuousTranscription)) {
        delete audiobook.continuousTranscription;
      }
      beginContinuousTranscription();
    };
    const paint = () => {
      control.innerHTML = icon(audiobook.transcriptionPaused ? 'play' : 'pause');
      control.setAttribute('aria-label', audiobook.transcriptionPaused ? 'Resume transcription' : 'Pause transcription');
    };
    paint();
    control.onclick = () => {
      audiobook.transcriptionPaused = !audiobook.transcriptionPaused;
      waitingForPower = workPaused();
      if (audiobook.transcriptionPaused) {
        liveCheck?.abort();
        state.cancelWordProbe();
        if (jobs.has(audiobook.id)) {
          audiobook.continuousTranscription = 'yielding';
          activity.stop(audiobook.id);
        }
      } else if (audiobook.continuousTranscription === 'yielding') {
        // The native worker can still be finishing a chunk after Pause.
        // Honor Resume once the worker releases its saved checkpoint.
        transcriptionQueue.then(resume).catch(report);
      } else resume();
      persist(audiobook);
      paint();
      sync();
    };
  }
  const powerTimer = canPrepare && setInterval(() => {
    lowBattery = batteryPaused();
    const low = workPaused();
    if (low === waitingForPower) {
      const progress = audioProgress.get(audiobook.id);
      if (!low && progress?.startedAt && !progress.through && !progress.percent &&
          state.chromeOpen && !document.hidden) renderNarrationStatus();
      return;
    }
    waitingForPower = low;
    if (low) { liveCheck?.abort(); state.cancelWordProbe(); }
    else beginContinuousTranscription();
    sync();
  }, 2000);
  const release = state.dispose;
  state.dispose = () => {
    state.cancelWordProbe();
    clearInterval(powerTimer);
    timingWork.abort();
    window.AndroidWhisper?.releaseWindowInput?.(windowInputKey);
    clearTimeout(clearNarrationStatus);
    clearTimeout(preparationTimer);
    clearHighlight();
    clearConfidence();
    if (frame !== undefined) cancelAnimationFrame(frame);
    audioElement.removeEventListener('play', onPlay);
    audioElement.removeEventListener('timeupdate', refill);
    audioElement.removeEventListener('pause', sync);
    audioElement.removeEventListener('seeking', onSeeking);
    audioElement.removeEventListener('seeked', sync);
    audioElement.removeEventListener('durationchange', renderNarrationStatus);
    release?.();
  };
  sync();
}

function updatePageNav(state) {
  if (window.AndroidMaterial) queueMicrotask(publishReader);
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
  const bookmarkCount = Object.keys(state.book.marks).length;
  const badge = $('bookmark-count');
  if (badge) badge.textContent = String(bookmarkCount);
  const marked = bookmarksOn(state, page).length > 0;
  $('bookmark').setAttribute('aria-pressed', String(marked));
  $('bookmark').setAttribute('aria-label', marked ? 'Remove page bookmark' : 'Bookmark page');
  const progress = $('reader-progress');
  const remaining = count - page - 1;
  progress.value = (page + 1) / count;
  progress.setAttribute('aria-valuetext', `Page ${page + 1} of ${count}, ${remaining} ${remaining === 1 ? 'page' : 'pages'} left`);
  const options = Object.keys(book.marks)
    .map(key => [key, displayFor(state, ...bookmarkPosition(key))])
    .sort((first, second) => first[1] - second[1])
    .map(([key, index]) => {
      const row = document.createElement('button');
      row.type = 'button';
      row.dataset.mark = key;
      row.innerHTML = icon('bookmark');
      row.append('Bookmarked page ' + (index + 1));
      return row;
    });
  $('page-marks').replaceChildren(...options);
  $('page-marks').hidden = !options.length;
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
  updatePageNav(state);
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
    const ink = attachInk(canvas, book, page, () => ({ ...state, stylus: settings.stylus }), () => { if (state.findMatch && !savedRanges(book.ink).some(r => r.page === state.findMatch.page && r.start === state.findMatch.start && r.end === state.findMatch.end)) { state.findMatch = undefined; globalThis.getSelection()?.removeAllRanges(); if ($('highlight-navigation')) $('highlight-navigation').hidden = true; if ($('highlight-in-book')) $('highlight-in-book').selected = false; renderPage(state); } persist(book); }, text, text && fragment);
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
  if (window.AndroidMaterial) return emitMaterial('edit', {value});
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
  if (window.AndroidMaterial) {
    publishAudio();
    publishReader();
    return;
  }
  const selected = [playback?.book, active?.book,
    books.find(book => book.id === localStorage.lastBook),
    books.find(book => book.id === localStorage.lastReading),
  ].find(book => book && !book.readingHidden);
  $('listening-reading').hidden = !selected || Boolean(active);
  if (selected) {
    const listening = selected.kind === 'audio';
    $('reading-shortcut-title').textContent = selected.title;
    $('resume-caption').textContent = listening ? 'Continue listening' : 'Continue reading';
    $('reading-shortcut').setAttribute('aria-label', (listening ? 'Open audiobook: ' : 'Resume reading: ') + selected.title);
    const openSelected = () => openBook(selected).catch(report);
    $('reading-shortcut').onclick = openSelected;
    const audioSession = listening && playback?.book === selected;
    const action = $('session-play');
    const playing = audioSession && !audioElement.paused;
    const label = audioSession ? (playing ? 'Pause audiobook' : 'Play audiobook') : (listening ? 'Open audiobook' : 'Resume reading');
    const symbol = audioSession ? (playing ? 'pause' : 'play') : 'resume';
    $('reading-shortcut').toggleAttribute('data-audio-session', audioSession);
    if (action.getAttribute('aria-label') !== label || action.dataset.symbol !== symbol) {
      action.dataset.symbol = symbol;
      action.innerHTML = icon(action.dataset.symbol);
      action.setAttribute('aria-label', label);
    }
    action.onclick = audioSession ? () => window.playbackCommand('toggle') : openSelected;
  }
}
function selectOption(label, value, selected = false) {
  const option = document.createElement('md-select-option');
  option.value = String(value);
  option.selected = selected;
  const headline = document.createElement('span');
  headline.slot = 'headline';
  headline.textContent = label;
  option.append(headline);
  return option;
}

const narrationSpeeds = [.75, 1, 1.15, 1.25, 1.5, 1.75, 2];
function installSpeed(container, book) {
  const select=document.createElement('md-filled-select');
  select.className='narration-speed';
  select.setAttribute('aria-label','Narration speed');
  const current = narrationSpeeds.includes(book.narrationSpeed) ? book.narrationSpeed : 1;
  select.append(...narrationSpeeds.map(speed => selectOption(speed + '×', speed, speed === current)));
  select.onchange=()=>{
    if (playback?.book!==book) return;
    book.narrationSpeed=Number(select.value);
    audioElement.defaultPlaybackRate=audioElement.playbackRate=book.narrationSpeed;
    persist(book);
  };
  container.append(select);
}

function audioSeekBar(id, label) {
  return `<div class="audio-seek-bar">
    <m3e-linear-progress-indicator variant="wavy" max="1" value="0" aria-hidden="true"></m3e-linear-progress-indicator>
    <span class="zoom-ruler" aria-hidden="true"></span>
    <md-slider id="${id}" min="0" max="0" step=".1" value="0" aria-label="${label}"></md-slider>
  </div>`;
}
function updateSeekWave(slider, paused) {
  const wave = slider.parentElement.querySelector('m3e-linear-progress-indicator');
  wave.variant = paused ? 'flat' : 'wavy';
  wave.value = slider.max > 0 ? slider.value / slider.max : 0;
}

// Keep native slider semantics for keyboard access. A pointer starts on a
// logarithmic overview; lifting it above the track narrows the time scale.
function installPrecisionSeek(slider, audio) {
  const track = slider.parentElement;
  let drag;
  const overview = fraction => 1800 * Math.expm1(fraction * Math.log1p(audio.duration / 1800));
  const fractionAt = x => {
    const rect = drag.rect;
    return Math.max(0, Math.min(1, (x - rect.left) / rect.width));
  };
  let frame;
  const display = time => {
    slider.max = 10000;
    const fraction = drag?.fine ? (time - drag.start) / drag.span : Math.log1p(time / 1800) / Math.log1p(audio.duration / 1800);
    slider.value = Math.round(10000 * fraction);
    slider.setAttribute('aria-valuetext',clock(time));
    updateSeekWave(slider,audio.paused);
  };
  function move(event) {
    const fraction = fractionAt(event.clientX);
    const fine = drag.y - event.clientY > 24;
    if (fine !== drag.fine) {
      drag.span = Math.min(audio.duration,300);
      drag.start = Math.max(0, Math.min(audio.duration-drag.span, drag.time-fraction*drag.span));
      drag.fine = fine;
      track.toggleAttribute('data-zoom',fine);
      if (fine) {
        track.dataset.start = clock(drag.start);
        track.dataset.end = clock(drag.start+drag.span);
      }
    }
    drag.time = fine ? drag.start + fraction*drag.span : overview(fraction);
    if (!frame) frame=requestAnimationFrame(() => {
      frame=undefined;
      if (!drag) return;
      display(drag.time);
      track.dataset.preview = clock(drag.time);
    });
  }
  track.addEventListener('pointerdown', event => {
    if (!event.isPrimary || event.button || !(audio.duration>0) || slider.disabled) return;
    event.preventDefault(); event.stopPropagation();
    track.setPointerCapture(event.pointerId);
    drag = {id:event.pointerId,y:event.clientY,fine:false,rect:slider.getBoundingClientRect()};
    move(event);
  },true);
  track.addEventListener('pointermove',event => { if (drag?.id===event.pointerId) move(event); });
  function finish(event) {
    if (drag?.id!==event.pointerId) return;
    if (event.type==='pointerup') { move(event); audio.currentTime=drag.time; }
    cancelAnimationFrame(frame); frame=undefined;
    track.removeAttribute('data-zoom');
    drag=undefined;
    delete track.dataset.preview;
  }
  for(const name of ['pointerup','pointercancel','lostpointercapture']) track.addEventListener(name,finish);
  slider.oninput = () => { if (!drag && audio.duration>0) audio.currentTime=overview(Number(slider.value)/10000); };
  return () => {
    if (!drag && audio.duration>0) display(audio.currentTime);
    return drag?.time ?? audio.currentTime;
  };
}

function installLinkedTransport(state, book) {
  const panel = document.createElement('section');
  panel.className = 'linked-reader-transport';
  panel.setAttribute('aria-label', 'Audiobook playback');
  panel.innerHTML = `<div class="linked-reader-actions" role="group" aria-label="Playback controls">
    <md-icon-button id="linked-skip-back" aria-label="Back 15 seconds">${icon('rewind15')}</md-icon-button>
    ${playbackButton('linked-play-toggle','Play audiobook')}
    <md-icon-button id="linked-skip-next" aria-label="Forward 15 seconds">${icon('forward15')}</md-icon-button>
  </div><div class="linked-seek-track">
    ${audioSeekBar('linked-reader-seek','Audiobook position')}
  </div><div class="listening-position"><output id="linked-reader-time"></output></div>`;
  $('reader').append(panel);
  $('reader').insertAdjacentHTML('beforeend', `<aside id="linked-preparation" role="status" hidden>
    <span class="work-control"><button type="button" id="pause-transcription"></button></span>
    <div class="transcribe-label"><span>Transcript</span><output aria-label="Audiobook transcription progress"></output></div>
  </aside>`);
  installSpeed(panel.querySelector('.listening-position'), book);
  const play = $('linked-play-toggle');
  const seek = $('linked-reader-seek');
  play.onclick = () => {
    window.playbackCommand('toggle');
  };
  $('linked-skip-back').onclick = () => window.playbackCommand('back');
  $('linked-skip-next').onclick = () => window.playbackCommand('forward');
  const syncSeek = installPrecisionSeek(seek,audioElement);
  const sync = () => {
    const available = playback?.book === book;
    play.disabled = seek.disabled = !available;
    const label = audioElement.paused ? 'Play' : 'Pause';
    if (play.dataset.status !== label) {
      play.dataset.status = label;
      play.setAttribute('aria-label', label + ' audiobook');
      play.innerHTML = icon(label.toLowerCase());
    }
    const time = syncSeek();
    panel.toggleAttribute('data-playing', available && !audioElement.paused);
    $('linked-reader-time').textContent = clock(time) + (audioElement.duration ? " / " + clock(audioElement.duration) : "");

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
  if (!playback || !audioElement.readyState || pendingSeek || audioElement.seeking) return;
  playback.book.time = audioElement.currentTime;
  saveAudioPosition(playback.book.id, playback.book.time).catch(report);
}
document.addEventListener('visibilitychange', () => { if (document.hidden) saveAudio(); });
function audioSource(book) {
  return folderDocumentUrl(book.folderFile) + '&media=1';
}

function preparePlayback(book, blob) {
  if (playback?.book === book) return;
  if (playback) stopPlayback();
  playback = { book, url: typeof blob === 'string' ? blob : URL.createObjectURL(blob) };
  audioElement.src = playback.url;
  audioElement.defaultPlaybackRate=audioElement.playbackRate=narrationSpeeds.includes(book.narrationSpeed) ? book.narrationSpeed : 1;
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
  if (command === 'play') startAudioPlayback().catch(report);
  if (command === 'pause') { active?.cancelWordProbe?.(); audioElement.pause(); }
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
async function startAudioPlayback() {
  // Play always uses the current media position. Timing repairs run alongside
  // playback, even when there are no confirmed words after a pause.
  active?.cancelWordProbe?.();
  playbackBuffering(true);
  try { await audioElement.play(); }
  catch (error) {
    // A quick Pause can supersede play() before playback has started.
    if (error.name !== 'AbortError' || !audioElement.paused) throw error;
  }
  finally { playbackBuffering(!audioElement.paused && audioElement.readyState < 3); }
}
app.addEventListener('click', event => {
  const button = event.target.closest('#linked-play-toggle,#audio-toggle,#session-play');
  if (!button || button.disabled || matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  // Animate the host so replacing its play/pause glyph cannot cancel feedback.
  button.animate([
    {transform:'scale(1)'},
    {transform:'scale(.76) rotate(-14deg)',offset:.22},
    {transform:'scale(1.08) rotate(5deg)',offset:.65},
    {transform:'scale(1)'}
  ], {duration:400,easing:'ease-out'});
}, true);
function playbackBuffering(busy) {
  for (const indicator of app.querySelectorAll('.play-morph m3e-loading-indicator')) {
    indicator.pullProgress = busy ? null : 0;
    indicator.parentElement.toggleAttribute('data-buffering', busy);
  }
}
for (const type of ['loadstart','seeking','seeked','play','stalled']) {
  audioElement.addEventListener(type, () => playbackBuffering(!audioElement.paused && audioElement.readyState < 3));
}
audioElement.addEventListener('waiting', () => playbackBuffering(!audioElement.paused));
for (const type of ['playing','canplay','pause','ended','error','emptied','abort']) {
  audioElement.addEventListener(type, () => playbackBuffering(false));
}
audioElement.addEventListener('loadedmetadata', () => {
  if (!pendingSeek && playback?.book.time && playback.book.time < audioElement.duration) audioElement.currentTime = playback.book.time;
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
  if (!playback || !audioElement.readyState || pendingSeek || audioElement.seeking) return;
  playback.book.time = audioElement.currentTime;
  if (Date.now() - audioSaveTime > 2500) {
    audioSaveTime = Date.now();
    saveAudio();
  }
  if (!active) refreshDock();
  syncReaderPlayback?.();
  if (active?.audio === audioElement && active.book === playback.book) {
    $('reader-progress').value = Number.isFinite(audioElement.duration) && audioElement.duration > 0
      ? audioElement.currentTime / audioElement.duration : 0;
    markTranscript(active);
  }
});
audioElement.addEventListener('error', () => { if (playback) notice('This device could not decode the audio file.', true); });

function audioProgressDisplay(book, progress) {
  if (progress?.fraction !== undefined) {
    const percent = Math.floor(progress.fraction * 100);
    return { percent, label: progressLabel(percent) };
  }
  if (!progress && book.transcriptComplete) return { percent: 100, label: '100%' };
  const duration = playback?.book === book ? audioElement.duration : undefined;
  const through = progress?.through || book.continuousThrough || book.continuousTranscript?.at(-1)?.end || 0;
  const percent = transcriptionPercent(progress?.percent, through, duration);
  if (percent) return { percent, label: progressLabel(percent) };
  if (through) return { percent, label: clock(through) };
  if (progress?.startedAt && !book.transcriptionPaused) {
    const elapsed = Math.floor((performance.now() - progress.startedAt) / 1000);
    return { percent, label: elapsed < 60 ? elapsed + 's' : Math.floor(elapsed / 60) + 'm ' + elapsed % 60 + 's' };
  }
  return { percent, label: '—' };
}

function updateAudioProgress(book, progress) {
  if (!progress.stage) progress.startedAt = audioProgress.get(book.id)?.startedAt ?? performance.now();
  audioProgress.set(book.id, progress);
  if (window.AndroidMaterial && playback?.book === book && active?.audio) publishAudio();
  active?.refreshTranscriptionProgress?.(book);
  const display = audioProgressDisplay(book, progress);
  if (active?.book === book && $('audio-status')) {
    $('audio-status').hidden = false;
    $('audio-status').querySelector('strong').textContent = progress.stage || 'Transcribing';
    $('transcription-meter').value = display.percent;
    $('transcription-percent').textContent = display.label;
    $('transcription-backend').textContent = progress.backend || 'Processing';
  }
  return display;
}

function setupAudio(state, blob) {
  const { book } = state;
  state.followLinked = Boolean(linkedEbook(book) && book.ebookLink.passages?.length);
  $('reader-body').innerHTML = `<div id="audio-art" class="album-art"></div>
    <aside id="audio-status" class="transcription-card" hidden>
      <div><strong>Transcribing</strong><output id="transcription-percent">0%</output></div>
      <m3e-circular-progress-indicator id="transcription-meter" class="transcription-meter" variant="wavy" max="100" aria-label="Transcription progress"></m3e-circular-progress-indicator>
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
    <md-filled-select id="audio-marks" aria-label="Jump to audio bookmark"></md-filled-select>
    <md-filled-tonal-button id="import-alignment" type="button">Import timing JSON</md-filled-tonal-button>
    <md-filled-tonal-button id="audio-link-settings" type="button" aria-haspopup="dialog" aria-controls="link-ebook">Link ebook</md-filled-tonal-button>
    <md-filled-tonal-button id="audio-follow-link" type="button" hidden>Follow ebook</md-filled-tonal-button>
    <md-filled-tonal-button id="transcribe" type="button" hidden>Transcribe</md-filled-tonal-button></div>
    <div class="audio-transport">
    <div class="seek-control"><output id="audio-current">00:00</output>
      ${audioSeekBar('audio-seek','Playback position')}
      <output id="audio-end">00:00</output></div>
    <div class="audio-transport-controls"><div class="playback-row">
      <md-icon-button id="audio-back" aria-label="Back 15 seconds">${icon('rewind15')}</md-icon-button>
      ${playbackButton('audio-toggle','Play')}
      <md-icon-button id="audio-next" aria-label="Forward 15 seconds">${icon('forward15')}</md-icon-button>
    </div></div></div>`;
  const heading = $('reader-title').parentElement;
  heading.classList.add('now-playing-heading');
  $('reader-kind').textContent = book.author || bookKind(book);
  footer.querySelector('.audio-transport').prepend(heading);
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
  installSpeed(footer.querySelector('.audio-transport-controls'), book);
  const scrubber = $('audio-seek');
  const play = $('audio-toggle');
  play.onclick = () => audio.paused ? startAudioPlayback().catch(report) : audio.pause();
  function syncPlayback() {
    if (active !== state) return;
    const label = audio.paused ? 'Play' : 'Pause';
    if (play.getAttribute('aria-label') !== label) {
      play.innerHTML = icon(label.toLowerCase());
      play.setAttribute('aria-label', label);
    }
    $('audio-current').textContent = clock(syncSeek());
    $('audio-end').textContent = clock(audio.duration);
    if (state.followLinked && !$('linked-audio-reader').hidden) updateLinkedPassage(state);
  }
  syncReaderPlayback = syncPlayback;
  const syncSeek = installPrecisionSeek(scrubber,audio);
  syncPlayback();
  refreshDock();
  $('audio-back').onclick = () => { audio.currentTime = Math.max(0, audio.currentTime - 15); };
  $('audio-next').onclick = () => { audio.currentTime = Math.min(audio.duration || audio.currentTime, audio.currentTime + 15); };
  $('audio-marks').onchange = event => {
    if (event.target.value) audio.currentTime = Number(event.target.value);
    event.target.value = '';
  };
  function audioMarks() {
    $('audio-marks').replaceChildren(selectOption('Bookmarks', '', true), ...Object.keys(book.marks)
      .map(time => selectOption(clock(Number(time)), time)));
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
  if (processing) updateAudioProgress(book, processing);
  renderTranscript(state);
}

function renderTranscript(state) {
  if (window.AndroidMaterial) {
    state.revision = (state.revision || 0) + 1;
    publishAudio();
    return;
  }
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

function retainCorroboration(windows, clips) {
  const proof = new Map(corroborateAcousticWords(windows, clips).map(cue => [cue.offset, cue]));
  for (const window of windows) for (const cue of window.cues) {
    const match = proof.get(cue.offset);
    if (match && match.start === cue.start && match.end === cue.end) cue.corroborated = true;
  }
}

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
    return { start: cue.start, end: cue.end, confidence: cue.confidence, word,
      offset: offset + cue.offset, endOffset: offset + cue.endOffset };
  });
  if (book.ebookLink !== previous || !books.includes(book)) throw new Error('The ebook link changed during import.');
  retainCorroboration([{cues: verified}], book.recognizedClips ?? []);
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
  const book = active?.book.kind === 'audio' ? active.book : null;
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
  const continuing = books.find(book => book.ebookLink && book.pendingTranscription === 'device' && window.AndroidWhisper?.hasWork(book.id));
  if (continuing) enqueue(continuing, 'device');
  for (const book of books) {
    if (book.folderFile) queueFolderCover(book);
    else measureBook(book);
    if (book.ebookLink && book !== continuing && book.pendingTranscription &&
        (book.pendingTranscription === settings.engine || book.continuousTranscription === 'running')) enqueue(book, book.pendingTranscription);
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

// Android's Material UI owns navigation and controls. The document process alone
// owns anchors, binary assets, ink and the audio clock. Never serialize a whole book.
const confirmations = new Map();
const emitMaterial = (name, data) => window.AndroidMaterial?.event(name, JSON.stringify(data));
const materialFields = ['title','author','year','publisher','editor','edition','series','isbn','catalogPageCount','favorite','tags'];
const materialPreferences = ['depth','whitePage','night','resume','rtl','stylus','formats','automaticUpdates',
  'copyFolderBooks','sort','palette','brightness','shelfMode'];
const subset = (obj, keys) => Object.fromEntries(keys.map(k=>[k,obj[k]]));
let libraryTimer;
const coverIds = new WeakMap();
let coverSequence = 0;
function scheduleLibrary() {
  if (libraryTimer) return;
  libraryTimer = setTimeout(() => {
    libraryTimer = undefined;
    const collection = libraryBooks().sort((a,b)=>bookOrders[settings.sort](a,b) || byTitle(a,b) || newest(a,b));
    const folders = groupLibrary(collection, folderSources);
    const parents = new Map();
    for (const f of folders) for (const b of f.books) parents.set(b,f.id);
    emitMaterial('library', {
      books:collection.map(b=>{
        if (b.cover && !coverIds.has(b.cover)) coverIds.set(b.cover, ++coverSequence);
        return {...subset(b,materialFields), ...subset(b,['id','kind','filename','opened','readingHidden','pageCount','color']),
          folder:parents.get(b), cover:coverIds.get(b.cover), label:bookKind(b), link:b.ebookLink?.bookId,
          pages:b.catalogPageCount || b.displayPosition?.count || b.pageCount, position:activityReadingPosition(b)};
      }),
      folders:folders.map(({books,...folder})=>folder), tags:[...tagIcons.values()], symbols:tagSymbols,
      settings:subset(settings,materialPreferences), sorts:sortOptions, formats:formatOptions
    });
  }, 35);
}
function publishReader() {
  const s = active;
  if (!s) return emitMaterial('reader',null);
  const b = s.book, page = displayIndex(s) || 0;
  emitMaterial('reader',{id:b.id,title:b.title,kind:b.kind, linked:s.linkedAudio?.id, chrome:s.chromeOpen,
    page,count:s.count,rtl:s.rtl,tool:s.tool,color:s.color,width:s.size,ready:Boolean(s.audio || s.selectTool),
    layout:b.readerLayout || 'width',
    marked:b.kind!=='audio' && bookmarksOn(s,page).length>0, text:hasTextSections(b),
    ...subset(b,['readingSize','readingFont','readingLeading','readingMarginX','readingMarginY'])});
}
function publishAudio() {
  const b = playback?.book;
  if (!b) return emitMaterial('audio',null);
  const progress = audioProgress.get(b.id), badge = $('linked-preparation');
  const current = audioElement.currentTime;
  const partial = previews.get(b.id);
  emitMaterial('audio',{id:b.id, title:b.title,time:current,duration:audioElement.duration,paused:audioElement.paused,
    rate:audioElement.playbackRate,workPaused:!!b.transcriptionPaused,busy:jobs.has(b.id),
    status:badge?.title || progress?.stage,backend:progress?.backend,
    ...audioProgressDisplay(b,progress),revision:active?.revision,
    segments:b.transcript?.length, index:b.transcript?.length ? timedIndex(b.transcript,current) : -1,
    preview:partial?.slice(-5).join(' ')});
}
function publishUpdate() {
  emitMaterial('update',{version:$('installed-version').textContent,status:$('update-status').textContent,
    available:!$('download-update').hidden,checking:$('check-updates').disabled});
}
function readCover(blob) {
  if (!blob) return null;
  return new Promise((resolve,reject)=>{
    const file = new FileReader();
    file.onload = () => resolve(file.result.split(',')[1]);
    file.onerror = () => reject(file.error);
    file.readAsDataURL(blob);
  });
}
async function runMaterial({op,id,value}) {
  const book = id && books.find(b=>b.id===id);
  const state = active, doc = state?.book, sound = playback?.book;
  const source = folderSources.find(f=>f.id===id);
  switch(op) {
    case 'sync': scheduleLibrary(); publishReader();publishAudio();publishUpdate();emitMaterial('jobs',activity.snapshot());break;
    case 'confirm': confirmations.get(id)?.(value); confirmations.delete(id);break;
    case 'edit': if (state && editAction && value!=null) await editAction(value); editAction=undefined;break;
    case 'open': if (book) await openBook(book);break;
    case 'close': closeReader();break;
    case 'cover': return readCover(book?.cover);
    case 'changeCover': if (book) { detailsBook=book;coverPicker.click(); }break;
    case 'save': {
      if (!book || !value.title?.trim()) throw new Error('Enter a title.');
      const changes = {...subset(value,materialFields),title:value.title.trim(),tags:tagNames(value.tags),
        catalogPageCount:Number(value.catalogPageCount)||undefined,spinePages:undefined,pendingPublicationMetadata:undefined};
      await saveBook({...book,...changes});
      Object.assign(book,changes);
      scheduleLibrary();break;
    }
    case 'favorite':
      if (book) { await saveBook({...book,favorite:value}); book.favorite=value; scheduleLibrary(); }
      break;
    case 'remove': if (book) { detailsBook=book;await $('delete').onclick(); }break;
    case 'hide':
      if(book){
        await saveBook({...book,readingHidden:true});
        book.readingHidden=true;
        if(localStorage.lastBook===book.id) delete localStorage.lastBook;
        if(localStorage.lastReading===book.id) delete localStorage.lastReading;
        scheduleLibrary();
      }
      break;
    case 'reset': if(book && await clearActivityReadingPosition(book)) scheduleLibrary();break;
    case 'tag': {
      const {name,symbol} = value;
      const key=tagKey(name);
      if (!name.trim() || !tagSymbols.includes(symbol)) return;
      if (tagKey(id)!==key && (tagIcons.has(key)||books.some(b=>b.tags.some(t=>tagKey(t)===key)))) throw new Error('Tag already exists.');
      const renamed=books.filter(b=>id&&b.tags.some(t=>tagKey(t)===tagKey(id)));
      const changed=renamed.map(b=>({...b,tags:b.tags.map(t=>tagKey(t)===tagKey(id)?name:t)}));
      if(changed.length) await saveBooks(changed);
      renamed.forEach((b,i)=>b.tags=changed[i].tags);
      tagIcons.delete(tagKey(id));tagIcons.set(key,{name,symbol});
      localStorage.tagIcons=JSON.stringify([...tagIcons]);scheduleLibrary();break;
    }
    case 'link': {
      const ebook = books.find(b=>b.id===value);
      if (!book || book.kind!=='audio' || (value && !ebook)) return;
      if(await saveEbookLink(book,ebook)) {
        if(ebook && (book.transcript?.length||book.continuousTranscript?.length||hasSampling())) queueEbookAlignment(book,ebook);
        scheduleLibrary();
        if(state && (doc===book||state.linkedAudio===book)) await openBook(book);
      }
      break;
    }
    case 'settings':
      for(const key of materialPreferences) if(Object.hasOwn(value,key)) settings[key]=value[key];
      localStorage.settings=JSON.stringify(settings);
      if ('automaticUpdates' in value) updates?.setAutomatic(settings.automaticUpdates);
      if ('sort' in value) scheduleLibrary();
      theme(); break;
    case 'files':chooseFiles();break;
    case 'folder':if(!importBusy&&!scanningFolder) pickFolder(source);break;
    case 'refresh':if(source) refreshFolder(source);break;
    case 'forget':if (source && !importBusy && !scanningFolder) {
      renderFolderSources();
      $('folder-sources').querySelectorAll('.remove-folder-path')[folderSources.indexOf(source)]?.click();
    } break;
    case 'stopJob':activity.stop(id);break;
    case 'dismiss':activity.dismiss(id);break;
    case 'clearJobs':$('clear-jobs').click();break;
    case 'check':$('check-updates').click();break;
    case 'download':$('download-update').click();break;
    case 'media':window.playbackCommand(value);break;
    case 'seek':window.playbackCommand('seek',value*1000);break;
    case 'speed':if(sound && narrationSpeeds.includes(value)){
      sound.narrationSpeed = audioElement.defaultPlaybackRate = audioElement.playbackRate = value;persist(sound);
    }break;
    case 'transcribe':$('transcribe')?.click();break;
    case 'pauseWork':$('pause-transcription')?.click();break;
    case 'alignment':$('alignment').click();break;
    case 'segments':
      if(!sound || sound!==doc) return [];
      return sound.transcript?.slice(value,value+32).map((seg,i)=>{
        const edit=sound.edits['segment-'+(i+value)];
        return {start:seg.start,text:edit??seg.text,words:edit===undefined?seg.words:[]};
      }) || [];
    case 'editSegment': {
      if (!doc?.transcript?.[value]) return;
      const key='segment-'+value;
      editText(doc.edits[key]??doc.transcript[value].text, text=>{
        doc.edits[key]=text;persist(doc);if(active===state)renderTranscript(state);
      });break;
    }
    case 'chrome':toggleReadingChrome(state,value);break;
    case 'bookmark':$('bookmark')?.click();break;
    case 'marks':return Object.keys(doc.marks).map(k=>doc.kind==='audio'?Number(k):displayFor(state,...bookmarkPosition(k))).sort((a,b)=>a-b);
    case 'page':gotoDisplayPage(state,value);break;
    case 'layout': if (['spread','width','page'].includes(value)) {
      $('reader-layout').value=value;
      $('reader-layout').onchange();
    } break;
    case 'match':gotoDisplayPage(state,displayFor(state,value.page,value.start),value,value.start);break;
    case 'highlights': return savedRanges(doc.ink).map(r=>({...r,displayPage:displayFor(state,r.page,r.start),
      match:sectionText(state,r.page)?.slice(r.start,r.end)}));
    case 'search':return value.trim()?findMatches(value.trim(),state.pages.length,i=>sectionText(state,i),
      r=>displayFor(state,r.page,r.start)):[];
    case 'editPage':editDisplayPage(state);break;
    case 'appearance': {
      if (['sans','serif'].includes(value)) document.querySelector('[data-reading-font="'+value+'"]')?.click();
      else if(['text-smaller','text-larger'].includes(value)) $(value).click();
      else if(['reading-margin-x','reading-margin-y','line-spacing'].includes(id)){
        $(id).value=String(value);$(id).onchange();
      } break;
    }
    case 'ink':if(value.color)state.color=value.color;if(value.width)state.size=value.width;break;
    case 'tool':state.selectTool?.(value);break;
    case 'undo':$('undo-ink')?.click();break;
  }
  if(state && state===active) publishReader();
  if(sound) publishAudio();
}
if (window.AndroidMaterial) {
  window.materialCommand = async command=>{
    try {
      const value=await runMaterial(command);
      if(command.request) emitMaterial('reply',{request:command.request,value});
    } catch (error) {
      if(command.request) emitMaterial('reply',{request:command.request,error:error.message});
      report(error);
    }
  };
  new MutationObserver(publishReader).observe($('reader'),{attributes:true,attributeFilter:['hidden','data-kind','data-controls']});
  new MutationObserver(publishUpdate).observe($('app-updates'),{childList:true,subtree:true,attributes:true,attributeFilter:['disabled','hidden']});
  // The document clock draws word highlights itself. Send slider ticks to
  // Flutter only while they are visible, keeping play/pause events immediate.
  audioElement.addEventListener('timeupdate',()=>{
    if(!document.hidden && (!active?.immersive || active.chromeOpen)) publishAudio();
  });
  for(const name of ['play','pause','seeked','ended','loadedmetadata','ratechange','emptied']) {
    audioElement.addEventListener(name,publishAudio);
  }
  document.addEventListener('visibilitychange',()=>{if(!document.hidden)publishAudio();});
  publishUpdate();
  emitMaterial('jobs',activity.snapshot());
}


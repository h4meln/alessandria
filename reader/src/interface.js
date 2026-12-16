import { documentExtensions } from './formats.js';
import { instrument } from './instruments.js';

const shapes = {
  batteryLow: '<rect x="2.5" y="6" width="17" height="12" rx="2"/><path d="M22 10v4M6 9v6" />',
  rewind15: '<path d="M10 2 6.5 5.5 10 9M7 5.5h5a8.2 8.2 0 1 1-8 9.8"/><text x="12" y="17" fill="currentColor" stroke="none" text-anchor="middle" font-family="system-ui,sans-serif" font-size="8" font-weight="700">15</text>',
  forward15: '<path d="m14 2 3.5 3.5L14 9m3-3.5h-5a8.2 8.2 0 1 0 8 9.8"/><text x="12" y="17" fill="currentColor" stroke="none" text-anchor="middle" font-family="system-ui,sans-serif" font-size="8" font-weight="700">15</text>',
  play: '<path d="m9 5 11 7-11 7z" fill="currentColor" stroke="none"/>',
  pause: '<path d="M8 5v14m8-14v14" stroke-width="3.5"/>',
  stop: '<rect x="6.5" y="6.5" width="11" height="11" rx="2" fill="currentColor" stroke="none"/>',
  settings: '<path d="m10 3-.5 2.1-1.8 1-2.1-.6-2 3.4 1.6 1.5v2.2l-1.6 1.5 2 3.4 2.1-.6 1.8 1L10 21h4l.5-2.1 1.8-1 2.1.6 2-3.4-1.6-1.5v-2.2l1.6-1.5-2-3.4-2.1.6-1.8-1L14 3z"/><circle cx="12" cy="12" r="3"/>',
  more: '<circle cx="5" cy="12" r="1.6" fill="currentColor"/><circle cx="12" cy="12" r="1.6" fill="currentColor"/><circle cx="19" cy="12" r="1.6" fill="currentColor"/>',
  search: '<circle cx="10.4" cy="10.4" r="5.7"/><path d="m15 15 4.7 4.7"/>',
  shelves: '<path d="M3 19.5h18M4 5.5h4v12H4zm5 2h4v10H9zm5-2 3.6-1 3.2 12-3.6 1zM5.5 8.5H7m-1.5 6H7"/>',
  sort: '<path d="M9 5h11M9 10h8m-8 5h5m-9 4V8m-2.5 8L5 19l2.5-3"/>',
  star: '<path d="m12 3 2.7 5.6 6.2.9-4.5 4.4 1.1 6.2-5.5-3-5.5 3 1-6.2L3 9.5l6.2-.9z"/>',
  recent: '<circle cx="12" cy="12" r="8"/><path d="M12 7v5l3 2"/>',
  calendar: '<rect x="4" y="5.5" width="16" height="15" rx="2"/><path d="M8 3.5v4m8-4v4M4 10h16m-12 4h2m3 0h2"/>',
  person: '<circle cx="12" cy="12" r="8.5"/><circle cx="12" cy="9.5" r="2.6"/><path d="M5.8 17.8a7.1 7.1 0 0 1 12.4 0"/>',
  jobs: '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M8 7V5a1 1 0 0 1 1-1h6a1 1 0 0 1 1 1v2M3 12h18"/>',
  covers: '<rect x="3" y="3" width="8" height="17" rx="1"/><rect x="14" y="5" width="7" height="15" rx="1"/>',
  list: '<path d="M8 6h13M8 12h13M8 18h13M3 6h1M3 12h1M3 18h1"/>',
  clearNotifications: '<path d="M4 6h16M4 11h12M4 16h6m5-1 5 5m0-5-5 5"/>',
  book: '<path d="M12 5.8A10.2 10.2 0 0 0 3 5v13a10.4 10.4 0 0 1 9 .8 10.4 10.4 0 0 1 9-.8V5a10.2 10.2 0 0 0-9 .8zm0 0v13M6 8.5l3 .5m6 0 3-.5M6 12l3 .5m6 0 3-.5"/>',
  manga: '<rect x="4" y="3" width="16" height="18" rx="2"/><path d="M4 12h16M13 12v9M7 8l2-2 2 2 3-2 3 2m-9 8h2m6 0h1"/>',
  audio: '<path d="M4.5 13v-1a7.5 7.5 0 0 1 15 0v1M5 12h2v7H5a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2zm12 0h2a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2h-2zm0 7c0 2-1 2-4 2"/>',
  tag: '<path d="M3.5 5v6l8.4 8.4 7.5-7.5L11 3.5H5z"/><circle cx="7.5" cy="7.5" r="1"/>',
  file: '<path d="M5 3.5h9l5 5v12H5zm9 0v5h5M8 12h8m-8 3h8m-8 3h5"/>',
  archive: '<path d="m3 7 2-3h14l2 3v13H3zm0 0h18M10 4v7h4V4m-4 11h4"/>',
  folder: '<path d="M3 7V5h6l2 2h10l-2 12H4zM4 10h16"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  minus: '<path d="M5 12h14"/>',
  close: '<path d="m6 6 12 12M18 6 6 18"/>',
  back: '<path d="m13.5 5-7 7 7 7M7 12h13"/>',
  resume: '<path d="M5 12h14m-7-7 7 7-7 7" stroke-width="2"/>',
  next: '<path d="m9.5 5 7 7-7 7M16 12H3"/>',
  bookmark: '<path class="bookmark-ribbon" d="M7.5 3.5H17a2 2 0 0 1 2 2v14.2a.8.8 0 0 1-1.25.66L12 16.5l-5.75 3.86A.8.8 0 0 1 5 19.7V6a2.5 2.5 0 0 1 2.5-2.5Z"/><path class="bookmark-stitch" d="M8.7 7h6.6"/><path class="bookmark-check" d="m8.8 10.5 2.1 2.1 4.5-4.6" display="none"/>',
  pencil: '<path fill="var(--tool-fill,#e1a44d)" d="m5 15 10-11 5 5L9 19l-5 1z"/><path d="m5 15 4 4m4.4-13.5 5 5M7.6 16.4 16 8"/>',
  marker: '<path fill="var(--tool-fill,#e0ca64)" d="m6 12 8-9 6 5-8 9-6 1z"/><path d="m6 12 6 5m-6 1-2 3h7l1-4m2-14 6 5"/>',
  eraser: '<path fill="var(--tool-fill,#cf8e91)" d="m4 13 8-9a2 2 0 0 1 2.8-.2l5.5 4.8a2 2 0 0 1 .2 2.8L13 20H9z"/><path d="m8 9 8.5 7.5M13 20h8"/>',
  undo: '<path d="M4 10h10a5 5 0 0 1 0 10h-4M8 5l-5 5 5 5"/>',
  edit: '<path d="M7 4h10M12 4v16M8 20h8M5 4v3m14-3v3"/>',
  type: '<path d="M4 8V5h16v3m-8-3v14m-4 0h8"/>',
  up: '<path d="m6 15 6-6 6 6"/>',
  check: '<path d="m5 12 4 4L19 6"/>',
  trash: '<path d="M3.5 6h17m-12 0V4h7v2m3 0-.9 14h-11L5.7 6M10 10v6m4-6v6"/>',
  refresh: '<path d="M19.5 10a7.7 7.7 0 0 0-13-3.4L4.5 9m0-5v5h5m-5 5a7.7 7.7 0 0 0 13 3.4l2-2.4m0 5v-5h-5"/>',
  link: '<path d="m10 8 2.5-2.5a3.45 3.45 0 0 1 5 5L15 13m-1 3-2.5 2.5a3.45 3.45 0 0 1-5-5L9 11m.6 3.4 4.8-4.8"/>',
  reset: '<path d="M3 10a9 9 0 1 1 1 7M3 4v6h6M12 7v5l3 2"/>',
  warning: '<path d="M10.5 4.7 3 18a1.5 1.5 0 0 0 1.3 2.2h15.4A1.5 1.5 0 0 0 21 18L13.5 4.7a1.7 1.7 0 0 0-3 0ZM12 9v4m0 3v.2"/>',
};

export const icon = (name, slot = '') => `<svg ${slot ? `slot="${slot}"` : ''} width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor"
  stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${shapes[name]}</svg>`;
export function iconButton(id, name, label, attributes = '') {
  const fab = id === 'manage-btn' || attributes.includes('data-close=');
  attributes = attributes.replace(/aria-pressed="(true|false)"/, (_, value) => value === 'true' ? 'toggle selected' : 'toggle');
  const tag = fab ? 'md-fab' : 'md-icon-button';
  return `<${tag} id="${id}" class="icon-btn" ${fab ? 'variant="primary"' : 'type="button"'}
    title="${label}" aria-label="${label}" ${attributes}>${icon(name, fab ? 'icon' : '')}</${tag}>`;
}
export function playbackButton(id, label, hidden = false) {
  return `<span class="play-morph" ${hidden ? 'hidden' : ''}>
    <m3e-loading-indicator pull-progress="0" aria-hidden="true"></m3e-loading-indicator>
    <md-filled-icon-button id="${id}" type="button" aria-label="${label}">${icon('play')}</md-filled-icon-button>
  </span>`;
}
const sourceAction = (id, name, label) => `<md-filled-tonal-button id="${id}" type="button">
  ${icon(name,'icon')}${label}</md-filled-tonal-button>`;
const filters = [
  ['all', 'shelves', 'All books'], ['favorite', 'star', 'Favorites'], ['recent', 'recent', 'Recent'],
  ['book', 'book', 'Books'], ['manga', 'manga', 'Manga'], ['audio', 'audio', 'Audiobooks'],
];
export const sortOptions = [
  ['recent', 'Recent activity'], ['title-asc', 'Title A–Z'], ['title-desc', 'Title Z–A'],
  ['author', 'Author A–Z'], ['added', 'Newest added'], ['pages', 'Most pages'],
];
export const formatOptions = [
  ['pdf', 'file', 'PDF'], ['epub', 'book', 'EPUB'], ['text', 'file', 'Other plain text'],
  ...documentExtensions.map(ext => [ext, 'file', ext.toUpperCase()]),
  ['manga', 'manga', 'Manga'], ['archive', 'archive', 'Archives'], ['audio', 'audio', 'Audio'],
];
const stepper = (name, label, min, max) => `<div class="setting-row"><label for="${name}">${label}</label>
  <div class="stepper">
    ${iconButton(name + '-minus', 'minus', 'Decrease ' + label.toLowerCase(), `data-step="${name}" data-amount="-1"`)}
    <input id="${name}" name="${name}" type="number" min="${min}" max="${max}" inputmode="numeric" required>
    ${iconButton(name + '-plus', 'plus', 'Increase ' + label.toLowerCase(), `data-step="${name}" data-amount="1"`)}
  </div></div>`;
const heading = (id, label) => `<header class="dialog-head"><h2 id="${id}-heading">${label}</h2>
  ${iconButton(id + '-close', 'close', 'Close ' + label.toLowerCase(), `data-close="${id}"`)}</header>`;
const save = label => `<md-filled-button class="primary" type="submit">${icon('check','icon')} ${label}</md-filled-button>`;

export const interfaceHtml = `
  <input id="files" type="file" multiple hidden>
  <input id="folder-files" type="file" webkitdirectory multiple hidden>
  <input id="alignment" type="file" accept=".json,application/json" hidden>
  <div id="notice" role="status" aria-live="polite"></div>
  <audio id="audio" preload="metadata"></audio>
  <dialog id="activity-panel" class="editorial-dialog" aria-label="Reading history">
    <header class="dialog-head">
      ${iconButton("activity-close", "close", "Close reading", 'data-close="activity-panel"')}</header>
    <section id="reading-activity-content" aria-label="Reading history">
      <p id="reading-activity-feedback" role="status"></p>
      <div id="reading-activity-list"></div>
    </section>
  </dialog>
  <dialog id="jobs-panel" class="editorial-dialog" aria-label="Jobs">
    <header class="dialog-head">${iconButton("jobs-close", "close", "Close jobs", 'data-close="jobs-panel"')}</header>
    <section id="job-activity-content" aria-label="Background jobs">
      <div class="job-history-tools"><md-filled-tonal-button id="clear-jobs" type="button">${icon('clearNotifications','icon')}Clear notifications</md-filled-tonal-button></div>
      <div id="activity-list"></div>
    </section>
  </dialog>
  <main id="library" aria-label="Library">
    <header class="library-top">
      
      ${iconButton('settings-btn', 'settings', 'Settings')}
      <div class="library-tools">
        <label class="search-box">${icon('search')}<input id="search" type="search" aria-label="Search library" placeholder="Search library"></label>
        <md-icon-button id="sort-open" type="button" class="icon-btn" aria-haspopup="dialog" aria-controls="library-sort" aria-label="Sort library">
          ${icon('sort')}
        </md-icon-button>
        ${iconButton('reading-activity-open', 'recent', 'Reading activity', 'aria-haspopup="dialog" aria-controls="activity-panel"')}
        <span class="counted-action"><md-icon-button type="button" class="icon-btn" id="activity-open" title="Jobs" aria-label="Jobs" aria-haspopup="dialog" aria-controls="jobs-panel">${icon('jobs')}</md-icon-button><span class="action-count" id="activity-summary" aria-hidden="true"></span></span>
        ${iconButton('refresh-folder', 'refresh', 'Refresh folder', 'disabled')}
      </div>
    </header>
    <div id="shelf-scroll">
      <div class="shelf-heading">
        <div class="shelf-location">
          <button id="open-shelf-folder" type="button" disabled>
            <span id="library-location-icon">${icon('folder')}</span>
            <span id="library-location"></span>
          </button>
          <p id="library-count" role="status"></p>
        </div>
        <nav id="folder-shelf-nav" aria-label="Imported folders" hidden>
          ${iconButton('shelf-previous-folder', 'back', 'Previous folder')}
          ${iconButton('shelf-next-folder', 'next', 'Next folder')}
        </nav>
        ${iconButton('shelf-list-toggle', 'covers', 'Cover view', 'aria-pressed="false"')}
      </div>
      <div id="library-link-mode" class="library-link-mode" hidden>
        ${icon('link')}<span id="library-link-label"></span><md-text-button id="library-link-cancel" type="button">Cancel</md-text-button>
      </div>
      <section id="listening-reading" hidden aria-label="Reading progress">
        <button id="reading-shortcut" type="button"><small id="resume-caption">Continue reading</small><strong id="reading-shortcut-title"></strong>${icon('resume')}</button>
        <md-filled-icon-button id="session-play" type="button" aria-label="Resume reading">${icon('resume')}</md-filled-icon-button>
      </section>
      <div class="shelf-viewport">
        <div id="shelf-peek-before" class="shelf-neighbor" aria-hidden="true" inert hidden></div>
        <section id="empty" class="empty" hidden>
          <m3e-shape class="empty-icon" name="arch">${icon('book')}</m3e-shape>
          <h2>The shelf is empty</h2><p id="empty-message">Add a book, comic or audiobook to get started.</p>
          <md-filled-button id="first-import" type="button" class="primary">${icon('plus','icon')} Import files</md-filled-button>
          <md-filled-tonal-button id="clear-library-filters" type="button" hidden>Clear search and filters</md-filled-tonal-button>
        </section>
        <section id="shelves" aria-label="Bookshelves"><div id="shelf-world"></div></section>
        <div id="shelf-peek-after" class="shelf-neighbor" aria-hidden="true" inert hidden></div>
      </div>
    </div>
    <div class="library-bottom">
      <nav id="filters" aria-label="Library filters">${filters.map(([key, name, label]) =>
        iconButton('filter-' + key, name, label, `data-filter="${key}" aria-pressed="${key === 'all'}"`)).join('')}
        ${iconButton('author-facet','person','Browse authors','data-browse="author" aria-pressed="false"')}
        ${iconButton('year-facet','calendar','Browse publication years','data-browse="year" aria-pressed="false"')}
        <span id="custom-tag-filters"></span>${iconButton('filter-tag', 'tag', 'Tags', 'aria-pressed="false"')}
      </nav>
      ${iconButton('manage-btn', 'shelves', 'Manage library')}
    </div>
  </main>
  <main id="reader" hidden></main>
  <dialog id="book-search" class="editorial-dialog" aria-labelledby="book-search-heading">
    <div class="book-search-sheet">
      ${heading('book-search', 'Find in book')}
      <form role="search" aria-label="Book text">
        <md-outlined-text-field type="search" name="query" label="Find text" placeholder="Search this book" maxlength="160" enterkeyhint="search" autofocus></md-outlined-text-field>
        <md-filled-button type="submit" class="primary">${icon('search','icon')} Find</md-filled-button>
      </form>
      <div class="book-search-scroll">
        <p class="book-search-status" aria-live="polite"></p>
        <ul class="book-search-results"></ul>
        <md-filled-tonal-button id="more-book-matches" type="button" hidden>Show more results</md-filled-tonal-button>
      </div>
    </div>
  </dialog>
  <dialog id="reader-navigation" class="editorial-dialog" aria-label="Go to page">
    <form id="reader-navigation-form">
      <header class="dialog-head">${iconButton('reader-navigation-close','close','Close page navigation','data-close="reader-navigation"')}</header>
      <div class="dialog-row-group page-jump-options">
        <label>Page <span class="page-jump-number"><input id="jump-page" type="number" min="1" step="1" inputmode="numeric" aria-label="Page number" required><span id="jump-page-total"></span></span></label>
        <button id="edit-page" type="button">${icon('edit')} Edit page text</button>
        <button type="submit">${icon('next')} Open page</button>
      </div>
      <div id="page-marks" class="dialog-row-group" role="group" aria-label="Bookmarks"></div>
    </form>
  </dialog>
  <dialog id="library-sort" class="editorial-dialog" aria-label="Sort library">
    <div class="sort-content">
      ${iconButton('library-sort-close','close','Close sort library','data-close="library-sort"')}
      <md-list class="sort-options" aria-label="Sort library">${sortOptions.map(([value, label]) =>
        `<md-list-item type="button" data-sort="${value}">${label}${icon('check','end')}</md-list-item>`).join('')}</md-list>
    </div>
  </dialog>
  <dialog class="sheet editorial-dialog" id="settings" aria-labelledby="settings-heading"><form id="settings-form">
    ${heading('settings', 'Settings')}
    <fieldset><legend>${icon('file')} Import formats</legend>
      <md-chip-set class="format-tiles" aria-label="Import formats">${formatOptions.map(([key, name, label]) =>
        `<md-filter-chip id="format-${key}" data-format="${key}" label="${label}" selected>${icon(name,'icon')}</md-filter-chip>`).join('')}</md-chip-set>
    </fieldset>
    <fieldset><legend>${icon('book')} Reader</legend>
      ${stepper('depth', 'Nested ZIP depth', 0, 8)}
      <label class="switch">White reading pages<md-switch name="whitePage" aria-label="White reading pages" icons show-only-selected-icon></md-switch></label><label class="switch">Warm night colors<md-switch name="night" aria-label="Warm night colors" icons show-only-selected-icon></md-switch></label><label class="switch">Open last book at launch<md-switch name="resume" aria-label="Open last book at launch" icons show-only-selected-icon></md-switch></label>
      <label class="switch">Read manga right to left<md-switch name="rtl" aria-label="Read manga right to left" icons show-only-selected-icon></md-switch></label>
      <label class="switch">Draw with stylus only<md-switch name="stylus" aria-label="Draw with stylus only" icons show-only-selected-icon></md-switch></label>
    </fieldset>
    <fieldset id="app-updates" hidden>
      <legend>${icon('refresh')} App updates</legend>
      <label class="switch">Check automatically<md-switch name="automaticUpdates" aria-label="Check automatically" aria-describedby="update-help" icons show-only-selected-icon></md-switch></label>
      <p class="muted" id="update-help">Check GitHub once a day while the app is open. Downloads start only when you choose.</p>
      <div class="update-details">
        <span id="installed-version"></span>
        <span id="update-status" role="status"></span>
      </div>
      <div class="update-actions">
        <md-filled-tonal-button id="check-updates" type="button">Check now</md-filled-tonal-button>
        <md-filled-button id="download-update" type="button" hidden>Download APK</md-filled-button>
      </div>
    </fieldset>

  </form></dialog>
  <dialog class="sheet editorial-dialog" id="tag-manager"><form id="new-tag-form"><label>Tag name<input id="new-tag-name" maxlength="80" required></label><fieldset id="new-tag-icons"><legend>Tag icon</legend></fieldset><button type="submit">Create tag</button>      <div class="tag-controls"><div id="filter-tag-cards" class="tag-cards"></div></div><button type="button" data-close="tag-manager" aria-label="Close">${icon("close")}</button></form></dialog>
  <dialog class="sheet editorial-dialog" id="manage" aria-labelledby="manage-heading"><form id="manage-form">
    <header class="dialog-head"><h2 id="manage-heading">Manage library</h2></header>
    <fieldset><legend>${icon('folder')} Sources</legend>
      <div class="tiles source-tiles">${sourceAction('import', 'file', 'Files')}${sourceAction('import-folder', 'folder', 'Folder')}</div><div id="folder-sources"></div>
      <label class="switch" hidden>Copy folder books into library<md-switch id="copy-folder-books" aria-label="Copy folder books into library" icons show-only-selected-icon></md-switch></label>
      <md-filled-select label="Filter" id="manage-filter">${filters.map(([key, , label]) => `<md-select-option value="${key}"><span slot="headline">${label}</span></md-select-option>`).join('')}</md-filled-select>

    </fieldset>

  </form>${iconButton('manage-close','close','Close manage library','data-close="manage"')}</dialog>
  <dialog id="details" class="editorial-dialog" aria-label="Book details"><form id="details-form">
    ${iconButton('details-close','close','Close book details','data-close="details"')}
    <figure class="detail-cover-display"><button id="change-detail-cover" aria-label="Change cover" type="button"><span id="detail-cover"></span></button>
      
      <input id="detail-cover-file" type="file" accept="image/*" hidden>
    </figure>
    <div class="detail-card-head">
      <span><span id="detail-kind-icon"></span><strong id="detail-kind"></strong></span>
      <span id="detail-favorite" hidden>${icon('star')} Favorite</span>
    </div>
    <div class="detail-summary">
      <div class="detail-reading-action"><md-filled-button id="read-details" type="submit" class="primary"></md-filled-button></div><div class="detail-identity">
        <h3 id="detail-title"></h3>
        <p id="detail-author" hidden></p>
        <p id="detail-filename" class="muted"></p>
      </div>
    </div>
    
    <section class="detail-progress" aria-label="Reading progress">
      <span class="detail-progress-icon">${icon('recent')}</span>
      <div><strong id="detail-position"></strong><md-linear-progress id="detail-progress-bar" aria-label="Reading progress" hidden></md-linear-progress></div>
      <small id="detail-bookmarks" hidden>${icon('star')} <span id="detail-bookmark-count"></span></small>
    </section>
    <button id="detail-link-ebook" class="linked-ebook-action" type="button" aria-haspopup="dialog" aria-controls="link-ebook" hidden>
      ${icon('link')}<span><strong id="detail-link-label">Link an ebook</strong><small id="detail-linked-ebook"></small></span>${icon('next')}
    </button>
    <md-filled-tonal-button id="detail-use-linked-ebook" type="button" hidden>Link this book</md-filled-tonal-button>
    <details id="edit-details">
      <summary>${icon('edit')} <span>Edit book information</span> ${icon('up')}</summary>
      <div class="detail-fields">
        <md-outlined-text-field label="Title" name="title" required maxlength="240"></md-outlined-text-field>
        <md-outlined-text-field label="Author" name="author" maxlength="240"></md-outlined-text-field>
        <md-outlined-text-field label="Tags" name="tags" maxlength="240" placeholder="Comma-separated"></md-outlined-text-field>
        <div id="detail-tag-cards" class="tag-cards"></div>
        <md-outlined-text-field label="Publication year" name="year" maxlength="4"></md-outlined-text-field>
        <md-outlined-text-field label="Publisher" name="publisher" maxlength="240"></md-outlined-text-field>
        <md-outlined-text-field label="Editor" name="editor" maxlength="240"></md-outlined-text-field>
        <md-outlined-text-field label="Series" name="series" maxlength="240"></md-outlined-text-field>
        <md-outlined-text-field label="Edition" name="edition" maxlength="240"></md-outlined-text-field>
        <md-outlined-text-field label="ISBN" name="isbn" maxlength="17"></md-outlined-text-field>
        <md-outlined-text-field label="Page count" name="catalogPageCount" type="number" min="1" max="1000000" placeholder="Automatic"></md-outlined-text-field>
        <label class="switch">Favorite<md-switch name="favorite" aria-label="Favorite" icons show-only-selected-icon></md-switch></label>
      </div>
    </details>
    <p id="detail-error" role="alert" hidden></p>
    <button id="delete" type="button" class="detail-delete-row">${icon('trash')} Remove from library ${icon('next')}</button>
  </form></dialog>
  <dialog id="edit" class="editorial-dialog" aria-labelledby="edit-heading"><form id="edit-form">
    ${heading('edit', 'Edit text')}
    <md-outlined-text-field type="textarea" id="edit-value" label="Text to edit" rows="12" required></md-outlined-text-field>
    <div class="dialog-actions">${save('Save changes')}</div>
  </form></dialog>
  <dialog id="link-ebook" class="editorial-dialog" aria-label="Link an ebook">
    ${iconButton('link-ebook-close','close','Close ebook linking','data-close="link-ebook"')}
    <section class="link-destination">
      <button id="link-browse-library" type="button">${icon('shelves')}<span>Choose from library</span></button>
      <div id="linked-cover-pair" role="img" hidden></div>
      ${iconButton('link-remove-book','close','Remove ebook link','hidden')}
      <p id="link-ebook-feedback" role="status"></p>
    </section>
  </dialog>
  <dialog id="confirmation" class="editorial-dialog" aria-labelledby="confirmation-title" aria-describedby="confirmation-message">
    <form method="dialog">
      <span class="confirmation-icon" aria-hidden="true">${icon('warning')}</span>
      <h2 id="confirmation-title"></h2>
      <p id="confirmation-message"></p>
      <div class="dialog-actions">
        <md-text-button type="submit" value="cancel" autofocus>Cancel</md-text-button>
        <md-filled-button id="confirmation-accept" type="submit" value="accept"></md-filled-button>
      </div>
    </form>
  </dialog>
`;

export const layoutChoices = [
  ['page','Fit page','M6 2h12v20H6zM9 6h6M9 10h6'],
  ['width','Fit width','M2 4v16m20-16v16M5 12h14m-11-3-3 3 3 3m8-6 3 3-3 3'],
  ['spread','Two pages','M2 4h9v16H2zM13 4h9v16h-9z'],
];
const spacingChoices = [[1.4,'Compact',2],[1.65,'Standard',4],[1.9,'Spacious',6]].map(([value,label,gap]) =>
  [String(value),label,`M3 ${12-gap}h18M3 12h18M3 ${12+gap}h18`]);
export function readerSelect(id,label,choices,selected) {
  return `<md-filled-select id="${id}" aria-label="${label}">${choices.map(([value,text,path]) =>
    `<md-select-option value="${value}" ${value === selected ? 'selected' : ''}><svg slot="start" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.65" aria-hidden="true"><path d="${path}"/></svg><span slot="headline">${text}</span></md-select-option>`).join('')}</md-filled-select>`;
}
export const readingAppearance = `<section id="reading-appearance" aria-label="Reading appearance" hidden>
  <div class="appearance-heading"><strong>Reading appearance</strong>${iconButton('close-appearance','close','Close reading appearance')}</div>
  <div class="reading-size">
    <span id="reading-size-label">Text size</span>
    <div class="reading-size-controls" role="group" aria-labelledby="reading-size-label">
      ${iconButton('text-smaller', 'minus', 'Decrease text size')}
      <output id="reading-scale" aria-live="polite">100%</output>
      ${iconButton('text-larger', 'plus', 'Increase text size')}
    </div>
  </div>
  <div class="appearance-row"><span>Typeface</span><m3e-button-group class="reading-typeface" variant="connected" aria-label="Typeface">
    <m3e-button type="button" variant="tonal" data-reading-font="serif">Serif</m3e-button>
    <m3e-button type="button" variant="tonal" data-reading-font="sans">Sans</m3e-button>
  </m3e-button-group></div>
  <div class="appearance-row"><label for="reading-margin-x">Side margins</label><md-slider id="reading-margin-x" min="16" max="64" step="4" aria-label="Side margins"></md-slider></div>
  <div class="appearance-row"><label for="reading-margin-y">Top and bottom margins</label><md-slider id="reading-margin-y" min="0" max="80" step="4" aria-label="Top and bottom margins"></md-slider></div>
  <div class="appearance-row"><span>Line spacing</span>${readerSelect('line-spacing','Line spacing',spacingChoices)}</div>
</section>`;

export function pageTools(rtl, reflowable, searchable) {
  return `<div class="reader-toolbar">
    <m3e-button-group class="page-buttons" variant="connected" aria-label="Page navigation">
      <m3e-button id="previous-page" type="button" variant="tonal" aria-label="${rtl ? 'Next page' : 'Previous page'}">${icon('back')}</m3e-button>
      <m3e-button id="page-position" variant="tonal" type="button" aria-haspopup="dialog" aria-controls="reader-navigation" aria-label="Go to page"></m3e-button>
      <m3e-button id="next-page" type="button" variant="tonal" aria-label="${rtl ? 'Previous page' : 'Next page'}">${icon('next')}</m3e-button>
    </m3e-button-group>
    <div class="reader-tool-actions" role="group" aria-label="Reader tools">
      ${reflowable ? iconButton('appearance-toggle', 'type', 'Reading appearance', 'aria-expanded="false" aria-controls="reading-appearance"') : ''}
      <span class="counted-action">${iconButton('bookmark', 'bookmark', 'Bookmark page')}<span class="action-count" id="bookmark-count"></span></span>
      ${searchable ? iconButton('book-search-open', 'search', 'Find in book', 'aria-haspopup="dialog" aria-controls="book-search"') : ''}
      ${searchable ? `${iconButton('highlight-in-book','marker','Browse highlights','aria-pressed="false"')}<div id="highlight-navigation" hidden>
        ${iconButton('previous-highlight', 'back', 'Previous highlight')}<output id="highlight-number"></output>${iconButton('highlight-phrases','list','Show highlighted phrases')}${iconButton('next-highlight', 'next', 'Next highlight')}
      </div>` : ''}
      ${iconButton('toggle-tools', 'pencil', 'Start drawing', 'aria-controls="tray-panel"')}
    </div>
  </div>
  <div id="tray-panel" hidden>
    <div id="ink-tools">
      <div class="ink-instruments" role="group" aria-label="Drawing tools">
        ${instrument('pen', 'Pen')}
        ${instrument('pencil', 'Pencil')}
        ${instrument('marker', 'Highlighter')}
        ${instrument('eraser', 'Eraser')}
      </div>
      <div id="ink-adjustments" class="ink-adjustments" hidden role="group" aria-label="Stroke controls">
        <label class="color-well"><input id="ink-color" type="color" value="#b64f34" aria-label="Ink color"></label>
        <md-slider id="ink-size" min="2" max="32" step="1" value="4" aria-label="Stroke width"></md-slider><output id="ink-width-value" for="ink-size">4 px</output>
      </div>
      ${iconButton('undo-ink', 'undo', 'Undo stroke')}
    </div>
    ${iconButton('stop-drawing', 'book', 'Return to reading tools')}
  </div>`;
}

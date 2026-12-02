import { instrument } from './instruments.js';

const shapes = {
  play: '<path d="m9 5 11 7-11 7z" fill="currentColor" stroke="none"/>',
  pause: '<path d="M8 5v14m8-14v14" stroke-width="3.5"/>',
  stop: '<rect x="6.5" y="6.5" width="11" height="11" rx="2" fill="currentColor" stroke="none"/>',
  more: '<circle cx="5" cy="12" r="1.6" fill="currentColor"/><circle cx="12" cy="12" r="1.6" fill="currentColor"/><circle cx="19" cy="12" r="1.6" fill="currentColor"/>',
  search: '<circle cx="10.4" cy="10.4" r="5.7"/><path d="m15 15 4.7 4.7"/>',
  shelves: '<path d="M3 19.5h18M4 5.5h4v12H4zm5 2h4v10H9zm5-2 3.6-1 3.2 12-3.6 1zM5.5 8.5H7m-1.5 6H7"/>',
  sort: '<path d="M9 5h11M9 10h8m-8 5h5m-9 4V8m-2.5 8L5 19l2.5-3"/>',
  star: '<path d="m12 3 2.7 5.6 6.2.9-4.5 4.4 1.1 6.2-5.5-3-5.5 3 1-6.2L3 9.5l6.2-.9z"/>',
  recent: '<circle cx="12" cy="12" r="8"/><path d="M12 7v5l3 2"/>',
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
  next: '<path d="m9.5 5 7 7-7 7M16 12H3"/>',
  bookmark: '<path d="M6 3.5h12v17l-6-4-6 4z"/>',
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
  reset: '<path d="M4 11a8 8 0 1 1 2.2 6M4 6v5h5m3-3v4l3 1.5"/>',
  warning: '<path d="M10.5 4.7 3 18a1.5 1.5 0 0 0 1.3 2.2h15.4A1.5 1.5 0 0 0 21 18L13.5 4.7a1.7 1.7 0 0 0-3 0ZM12 9v4m0 3v.2"/>',
};

export const icon = name => `<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor"
  stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${shapes[name]}</svg>`;
export const iconButton = (id, name, label, attributes = '') => `<button id="${id}" class="icon-btn" type="button"
  title="${label}" aria-label="${label}" ${attributes}>${icon(name)}</button>`;
const tile = (id, name, label, attributes = '') => `<button id="${id}" class="tile" type="button" ${attributes}>
  ${icon(name)}<span>${label}</span><i>${icon('plus')}</i></button>`;
const filters = [
  ['all', 'shelves', 'All books'], ['favorite', 'star', 'Favorites'], ['recent', 'recent', 'Recent'],
  ['book', 'book', 'Books'], ['manga', 'manga', 'Manga'], ['audio', 'audio', 'Audiobooks'],
];
export const sortOptions = [
  ['recent', 'Recent activity'], ['title-asc', 'Title A–Z'], ['title-desc', 'Title Z–A'],
  ['author', 'Author A–Z'], ['added', 'Newest added'], ['pages', 'Most pages'],
];
export const formatOptions = [
  ['pdf', 'file', 'PDF'], ['epub', 'book', 'EPUB'], ['text', 'file', 'Text'],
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
const save = label => `<button class="primary" type="submit">${icon('check')} ${label}</button>`;

export const interfaceHtml = `
  <input id="files" type="file" multiple hidden>
  <input id="folder-files" type="file" webkitdirectory multiple hidden>
  <input id="alignment" type="file" accept=".json,application/json" hidden>
  <div id="notice" role="status" aria-live="polite"></div>
  <audio id="audio" preload="metadata"></audio>
  <aside id="session-dock" aria-label="Reading and activity">
    <button type="button" id="session-open" hidden><span id="session-symbol"></span><span class="session-copy">
      <strong id="session-title"></strong><small id="session-detail"></small></span></button>
    <button type="button" id="session-play" aria-label="Play" hidden>${icon('play')}</button>
    <button type="button" id="session-stop" aria-label="Stop playback" hidden>${icon('stop')}</button>
    <button type="button" id="activity-open" aria-haspopup="dialog" aria-controls="activity-panel">${icon('recent')}<span>Jobs</span><small id="activity-summary"></small></button>
  </aside>
  <dialog id="activity-panel" class="editorial-dialog" aria-labelledby="activity-heading">
    <header class="dialog-head"><h2 id="activity-heading">Activity</h2>
      ${iconButton('activity-close', 'close', 'Close activity', 'data-close="activity-panel"')}</header>
    <div class="activity-views" role="group" aria-label="Activity views">
      <button id="reading-activity-view" type="button" aria-pressed="true" aria-controls="reading-activity-content">${icon('book')} Reading</button>
      <button id="job-activity-view" type="button" aria-pressed="false" aria-controls="job-activity-content">${icon('recent')} Jobs</button>
    </div>
    <section id="reading-activity-content" aria-label="Reading history">
      <p id="reading-activity-feedback" role="status"></p>
      <div id="reading-activity-list"></div>
    </section>
    <section id="job-activity-content" aria-label="Background jobs" hidden>
      <button type="button" id="enable-job-notifications" hidden>Enable Android job notifications</button>
      <div id="activity-list"></div>
    </section>
  </dialog>
  <main id="library" aria-labelledby="library-title">
    <header class="library-top">
      <h1 id="library-title">Library</h1>
      ${iconButton('settings-btn', 'more', 'Settings')}
      <div class="library-tools">
        <label class="search-box">${icon('search')}<input id="search" type="search" aria-label="Search library" placeholder="Search library"></label>
        <button id="sort-open" type="button" class="icon-btn" aria-haspopup="dialog" aria-controls="library-sort">
          ${icon('sort')}
        </button>
        ${iconButton('reading-activity-open', 'recent', 'Reading activity', 'aria-haspopup="dialog" aria-controls="activity-panel"')}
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
      </div>
      <div id="library-link-mode" class="library-link-mode" hidden>
        <span id="library-link-label"></span><button id="library-link-cancel" type="button">Cancel</button>
      </div>
      <section id="listening-reading" hidden aria-label="Reading progress">
        <span class="resume-icon">${icon('book')}</span><span><small>Continue reading</small><strong id="reading-shortcut-title"></strong></span>
        <button id="reading-shortcut" type="button">Resume</button>
      </section>
      <div class="shelf-viewport">
        <div id="shelf-peek-before" class="shelf-neighbor" aria-hidden="true" inert hidden></div>
        <section id="empty" class="empty" hidden>
          <span class="empty-icon">${icon('book')}</span>
          <h2>The shelf is empty</h2><p id="empty-message">Add a book, comic or audiobook to get started.</p>
          <button id="first-import" type="button" class="primary">${icon('plus')} Import files</button>
          <button id="clear-library-filters" type="button" hidden>Clear search and filters</button>
        </section>
        <section id="shelves" aria-label="Bookshelves"></section>
        <div id="shelf-peek-after" class="shelf-neighbor" aria-hidden="true" inert hidden></div>
      </div>
    </div>
    <div class="library-bottom">
      <nav id="filters" aria-label="Library filters">${filters.map(([key, name, label]) =>
        iconButton('filter-' + key, name, label, `data-filter="${key}" aria-pressed="${key === 'all'}"`)).join('')}
        ${iconButton('filter-tag', 'tag', 'Tags', 'aria-pressed="false"')}
      </nav>
      ${iconButton('manage-btn', 'shelves', 'Manage library')}
    </div>
  </main>
  <main id="reader" hidden></main>
  <dialog id="book-search" class="editorial-dialog" aria-labelledby="book-search-heading">
    <div class="book-search-sheet">
      ${heading('book-search', 'Find in book')}
      <form role="search" aria-label="Book text">
        <input type="search" name="query" aria-label="Find text" placeholder="Search this book" maxlength="160" enterkeyhint="search" autofocus>
        <button type="submit" class="primary">${icon('search')} Find</button>
      </form>
      <div class="book-search-scroll">
        <p class="book-search-status" aria-live="polite"></p>
        <ul class="book-search-results"></ul>
        <button id="more-book-matches" type="button" hidden>Show more results</button>
      </div>
    </div>
  </dialog>
  <dialog id="reader-navigation" class="editorial-dialog" aria-labelledby="reader-navigation-heading">
    <form id="reader-navigation-form">
      ${heading('reader-navigation', 'Go to page')}
      <div class="dialog-row-group page-jump-options">
        <label>Page <span class="page-jump-number"><input id="jump-page" type="number" min="1" step="1" inputmode="numeric" aria-label="Page number" required><span id="jump-page-total"></span></span></label>
        <label>Bookmark <select id="page-marks" aria-label="Jump to bookmark"><option value="">Choose page</option></select></label>
        <button id="edit-page" type="button">${icon('edit')} Edit page text</button>
        <button id="book-highlights-open" type="button" aria-haspopup="dialog" aria-controls="highlights">${icon('marker')} Saved highlights</button>
      </div>
      <div class="dialog-actions"><button class="primary" type="submit">${icon('next')} Open page</button></div>
    </form>
  </dialog>
  <dialog id="highlights" class="editorial-dialog" aria-labelledby="highlights-heading">
    ${heading('highlights', 'Highlights')}
    <div class="highlights-intro">
      <h3 class="highlights-book"></h3>
      <p class="highlights-status" role="status"></p>
    </div>
    <ul class="highlight-list" aria-label="Saved phrases"></ul>
  </dialog>
  <dialog id="library-sort" class="editorial-dialog" aria-labelledby="library-sort-heading">
    <div class="sort-content">
      ${heading('library-sort', 'Sort library')}
      <div class="sort-options">${sortOptions.map(([value, label]) =>
        `<button type="button" data-sort="${value}" aria-pressed="false"><span>${label}</span>${icon('check')}</button>`).join('')}</div>
    </div>
  </dialog>
  <dialog class="sheet editorial-dialog" id="settings" aria-labelledby="settings-heading"><form id="settings-form">
    ${heading('settings', 'Settings')}
    <fieldset><legend>${icon('file')} Import formats</legend>
      <div class="tiles format-tiles">${formatOptions.map(([key, name, label]) =>
        tile('format-' + key, name, label, `data-format="${key}" aria-pressed="true"`)).join('')}</div>
    </fieldset>
    <fieldset><legend>${icon('book')} Reader</legend>
      ${stepper('depth', 'Nested ZIP depth', 0, 8)}
      <label>Theme <select name="theme"><option value="paper">Paper</option><option value="dark">Dark</option></select></label>
      <label class="switch"><input name="resume" type="checkbox"> Open last book at launch</label>
      <label class="switch"><input name="rtl" type="checkbox"> Read manga right to left</label>
      <label class="switch"><input name="stylus" type="checkbox"> Draw with stylus only</label>
    </fieldset>
    <fieldset><legend>${icon('audio')} Transcription</legend>
      <label>Engine <select name="engine"><option value="device">On device</option><option value="server">Server</option></select></label>
      <p id="engine-help" class="muted"></p>
      <div id="server-fields">
        <label>Server URL <input name="endpoint" type="url" placeholder="https://host/transcribe" aria-describedby="settings-error"></label>
        <label>Access token <input name="token" type="password" autocomplete="off"></label>
      </div>
      <p id="settings-error" role="alert" hidden></p>
      <fieldset class="audio-presets"><legend>Maximum audio size (MiB)</legend>
        <div class="presets">${[512, 1024, 2048].map(size => `<label><input type="radio" name="maxAudioMiB" value="${size}" required><span>${size}</span></label>`).join('')}</div>
        <p id="size-recommendation" class="muted" hidden></p>
      </fieldset>
      <div id="cpu-setting">
        <label>On-device backend <select name="whisperBackend">
          <option value="auto">Auto</option><option value="gpu">GPU</option><option value="cpu">Multicore CPU</option>
        </select></label>
        <p id="device-stats" class="muted"></p>
      </div>
      <label>Language <input name="language" maxlength="8" pattern="[A-Za-z]{0,8}" placeholder="Auto-detect"></label>
      <label class="switch"><input name="auto" type="checkbox"> Transcribe new audiobooks automatically</label>
    </fieldset>
    <div class="dialog-actions">${save('Save settings')}</div>
  </form></dialog>
  <dialog class="sheet editorial-dialog" id="manage" aria-labelledby="manage-heading"><form id="manage-form">
    ${heading('manage', 'Manage library')}
    <fieldset><legend>${icon('folder')} Sources</legend>
      <div class="tiles source-tiles">${tile('import', 'file', 'Files')}${tile('import-folder', 'folder', 'Folder')}<div id="folder-sources"></div></div>
      <label class="switch" hidden><input id="copy-folder-books" type="checkbox"> Copy folder books into library</label>
    </fieldset>
    <fieldset><legend>${icon('shelves')} Bookshelf</legend>
      <label class="switch"><input name="scaleSpines" type="checkbox"> Size spines by page count</label>
      <label>Filter <select id="manage-filter">${filters.map(([key, , label]) => `<option value="${key}">${label}</option>`).join('')}</select></label>
      <div class="tag-controls"><label>Tags <select id="tag-filter" aria-label="Filter by tag"></select></label><div id="filter-tag-cards" class="tag-cards"></div></div>
    </fieldset>
    <div class="dialog-actions">${save('Apply')}</div>
  </form></dialog>
  <dialog id="details" class="editorial-dialog" aria-labelledby="details-heading"><form id="details-form">
    ${heading('details', 'Book details')}
    <div class="detail-card-head">
      <span><span id="detail-kind-icon"></span><strong id="detail-kind"></strong></span>
      <span id="detail-favorite" hidden>${icon('star')} Favorite</span>
    </div>
    <div class="detail-summary">
      <div id="detail-cover"></div>
      <div class="detail-identity">
        <h3 id="detail-title"></h3>
        <p id="detail-author" hidden></p>
        <p id="detail-filename" class="muted"></p>
      </div>
    </div>
    <section class="detail-progress" aria-label="Reading progress">
      <span class="detail-progress-icon">${icon('recent')}</span>
      <div><strong id="detail-position"></strong><progress id="detail-progress-bar" max="1" aria-label="Reading progress" hidden></progress></div>
      <small id="detail-bookmarks" hidden>${icon('star')} <span id="detail-bookmark-count"></span></small>
    </section>
    <button id="detail-link-ebook" class="linked-ebook-action" type="button" aria-haspopup="dialog" aria-controls="link-ebook" hidden>
      ${icon('link')}<span><strong>Link an ebook</strong><small id="detail-linked-ebook"></small></span>${icon('next')}
    </button>
    <button id="detail-use-linked-ebook" type="button" hidden>Link this book</button>
    <button id="book-highlights" type="button" aria-haspopup="dialog" aria-controls="highlights" hidden>
      ${icon('marker')} <span>Highlights</span> ${icon('next')}
    </button>
    <details id="edit-details">
      <summary>${icon('edit')} <span>Edit book information</span> ${icon('up')}</summary>
      <div class="detail-fields">
        <label>Title <input name="title" required maxlength="240"></label>
        <label>Author <input name="author" maxlength="240"></label>
        <label>Tags <input name="tags" maxlength="240" placeholder="Comma-separated"></label>
        <div id="detail-tag-cards" class="tag-cards"></div>
        <label>Spine page count <input name="spinePages" type="number" min="1" max="1000000" placeholder="Automatic"></label>
        <label class="switch"><input name="favorite" type="checkbox"> Favorite</label>
      </div>
    </details>
    <p id="detail-error" role="alert" hidden></p>
    <div class="dialog-actions"><button id="delete" type="button">${icon('trash')} Remove from library</button><button id="save-details" type="submit">${icon('check')} Save changes</button>
    <button id="read-details" type="submit" class="primary">${icon('book')} Open book</button></div>
  </form></dialog>
  <dialog id="edit" class="editorial-dialog" aria-labelledby="edit-heading"><form id="edit-form">
    ${heading('edit', 'Edit text')}
    <textarea id="edit-value" aria-label="Text to edit" rows="12" required></textarea>
    <div class="dialog-actions">${save('Save changes')}</div>
  </form></dialog>
  <dialog id="link-ebook" class="editorial-dialog" aria-labelledby="link-ebook-heading"><form id="link-ebook-form">
    ${heading('link-ebook', 'Link an ebook')}
    <fieldset><legend>Read along with the audiobook</legend>
      <p id="link-selected-book"></p>
      <button id="link-browse-library" type="button">Choose from library</button>
      <button id="link-remove-book" type="button" hidden>Remove link</button>
      <p id="link-ebook-info" class="muted"></p>
      <p id="link-ebook-feedback" role="status"></p>
      <div class="link-timing-actions">
        <button id="linked-import-timing" type="button">Import timing JSON</button>
        <button id="linked-transcribe" type="button">Transcribe audiobook</button>
        <button id="link-ebook-quick" type="submit">Quick alignment · 20 min</button>
      </div>
    </fieldset>
    <div class="dialog-actions">
      <button id="link-ebook-save" type="submit">Save link</button>
      <button id="link-ebook-match" type="submit" class="primary">Match timing</button>
    </div>
  </form></dialog>
  <dialog id="confirmation" class="editorial-dialog" aria-labelledby="confirmation-title" aria-describedby="confirmation-message">
    <form method="dialog">
      <span class="confirmation-icon" aria-hidden="true">${icon('warning')}</span>
      <h2 id="confirmation-title"></h2>
      <p id="confirmation-message"></p>
      <div class="dialog-actions">
        <button type="submit" value="cancel" autofocus>Cancel</button>
        <button id="confirmation-accept" class="primary" type="submit" value="accept"></button>
      </div>
    </form>
  </dialog>
`;

export const readingAppearance = `<section id="reading-appearance" aria-label="Reading appearance" hidden>
  <div class="reading-size">
    <span id="reading-size-label">Text size</span>
    <div class="reading-size-controls" role="group" aria-labelledby="reading-size-label">
      ${iconButton('text-smaller', 'minus', 'Decrease text size')}
      <output id="reading-scale" aria-live="polite">100%</output>
      ${iconButton('text-larger', 'plus', 'Increase text size')}
    </div>
  </div>
  <div class="reading-typeface" role="group" aria-label="Typeface">
    <button type="button" data-reading-font="serif" aria-pressed="true">Serif</button>
    <button type="button" data-reading-font="sans" aria-pressed="false">Sans</button>
  </div>
</section>`;

export function pageTools(rtl, reflowable, searchable) {
  return `<div class="reader-toolbar">
    <nav class="page-buttons" aria-label="Page navigation">
      ${iconButton('previous-page', 'back', rtl ? 'Next page' : 'Previous page')}
      <button id="page-position" type="button" aria-haspopup="dialog" aria-controls="reader-navigation" aria-label="Go to page"></button>
      ${iconButton('next-page', 'next', rtl ? 'Previous page' : 'Next page')}
    </nav>
    <div class="reader-tool-actions" role="group" aria-label="Reader tools">
      ${reflowable ? iconButton('appearance-toggle', 'type', 'Reading appearance', 'aria-expanded="false" aria-controls="reading-appearance"') : ''}
      ${iconButton('bookmark', 'star', 'Bookmark', 'aria-pressed="false"')}
      ${searchable ? iconButton('book-search-open', 'search', 'Find in book', 'aria-haspopup="dialog" aria-controls="book-search"') : ''}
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
      <div class="ink-adjustments" role="group" aria-label="Stroke controls">
        <label class="color-well"><input id="ink-color" type="color" value="#b64f34" aria-label="Ink color"></label>
        <input id="ink-size" type="range" min="2" max="32" value="4" aria-label="Stroke width">
        ${iconButton('undo-ink', 'undo', 'Undo stroke')}
      </div>
    </div>
    ${iconButton('stop-drawing', 'book', 'Return to reading tools')}
  </div>`;
}

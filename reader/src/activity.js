import { icon } from './interface.js';
import { progressLabel } from './transcription-progress.js';

export function createActivityPanel(reading) {
  const live = new Map();
  let history;
  try { history = JSON.parse(localStorage.activityHistory || '[]'); } catch { history = []; }
  const list = document.getElementById('activity-list');
  const readingList = document.getElementById('reading-activity-list');
  const readingFeedback = document.getElementById('reading-activity-feedback');
  const label = document.getElementById('activity-summary');
  const panel = document.getElementById('activity-panel');
  const jobsPanel = document.getElementById('jobs-panel');
  const button = document.getElementById('activity-open');
  const persist = () => { localStorage.activityHistory = JSON.stringify(history); };
  function releaseCovers() {
    for (const image of readingList.querySelectorAll('img')) URL.revokeObjectURL(image.src);
    readingList.replaceChildren();
  }
  function emptyState(symbol, shape, message) {
    const empty = document.createElement('div');
    empty.className = 'activity-empty';
    const mark = document.createElement('m3e-shape');
    mark.name = shape;
    mark.setAttribute('aria-hidden', 'true');
    mark.innerHTML = icon(symbol);
    const description = document.createElement('p');
    description.textContent = message;
    empty.append(mark, description);
    return empty;
  }
  function renderReading() {
    releaseCovers();
    const books = reading.books();
    if (!books.length) {
      readingList.append(emptyState('book', 'arch', 'Open a book or audiobook to add it to your reading history.'));
      return;
    }
    for (const book of books) {
      const row = document.createElement('article');
      row.className = 'reading-activity-row';
      row.dataset.book = book.id;
      const top = document.createElement('div');
      top.className = 'reading-activity-item';

      const resume = document.createElement('button');
      resume.type = 'button';
      resume.className = 'reading-activity-resume';
      resume.setAttribute('aria-label', 'Resume ' + book.title);
      const thumbnail = document.createElement('span');
      thumbnail.className = 'reading-activity-cover';
      thumbnail.setAttribute('aria-hidden', 'true');
      thumbnail.append(reading.cover(book));
      const info = document.createElement('span');
      info.className = 'reading-activity-copy';
      const title = document.createElement('strong');
      title.textContent = book.title;
      const position = document.createElement('small');
      position.id = 'reading-position-' + book.id;
      position.textContent = reading.position(book);
      resume.setAttribute('aria-describedby', position.id);
      info.append(title, position);
      resume.append(info);
      resume.onclick = () => {
        panel.close();
        reading.resume(book);
      };

      const actions = document.createElement('div');
      actions.className = 'reading-activity-actions';

      function addAction(symbol, caption, accessibleName, callback, message) {
        const button = document.createElement('md-filled-tonal-button');
        button.type = 'button';
        button.innerHTML = icon(symbol, 'icon');
        button.append(document.createTextNode(caption));
        button.setAttribute('aria-label', accessibleName);
        button.onclick = async () => {
          readingFeedback.textContent = '';
          readingFeedback.classList.remove('error');
          const controls = [...row.querySelectorAll('button,md-filled-tonal-button')];
          for (const control of controls) control.disabled = true;
          try {
            if (!await callback(book) || !panel.open) return;
            renderReading();
            readingFeedback.textContent = message;
            const updated = [...readingList.children].find(item => item.dataset.book === book.id);
            (updated?.querySelector('.reading-activity-actions md-filled-tonal-button') || panel.querySelector('[data-close]')).focus();
          } catch (error) {
            readingFeedback.classList.add('error');
            readingFeedback.textContent = error.message || String(error);
          } finally {
            for (const control of controls) control.disabled = false;
            if (button.isConnected && !actions.hidden) button.focus();
          }
        };
        actions.append(button);
      }
      addAction('reset', 'Clear', 'Clear position for ' + book.title, reading.clear, 'Saved position cleared.');
      addAction('trash', 'Delete', 'Remove ' + book.title + ' from reading activity', reading.remove, 'Removed from reading activity.');
      top.append(resume, actions);
      row.append(thumbnail, top);
      row.insertAdjacentHTML('beforeend', `<span class="resume-history-symbol" aria-hidden="true">${icon(book.kind === 'audio' ? 'audio' : 'book')}</span>`);
      readingList.append(row);
    }
  }
  document.getElementById('clear-jobs').onclick = () => { history = []; persist(); renderJobs(); };
  function renderJobs() {
    if (window.AndroidMaterial) {
      window.AndroidMaterial.event('jobs', JSON.stringify(snapshot()));
      return;
    }
    document.getElementById('clear-jobs').disabled = !history.length;
    label.textContent = live.size ? String(live.size) : '';
    button.setAttribute('aria-label', live.size ? `Jobs, ${live.size} active` : 'Jobs');
    if (!jobsPanel.open) return;
    const focused = document.activeElement?.dataset?.operation;
    let replacement;
    list.replaceChildren();
    if (!live.size && !history.length) {
      list.append(emptyState('jobs', '6-sided-cookie', 'Folder imports and transcriptions appear here.'));
      return;
    }
    const group = (title, hasEntries) => {
      if (!hasEntries) return null;
      const section = document.createElement('section');
      section.className = 'activity-group';
      const heading = document.createElement('h3');
      heading.textContent = title;
      section.append(heading);
      list.append(section);
      return section;
    };
    const activeGroup = group('In progress', live.size);
    const recentGroup = group('Recent activity', history.length);
    for (const operation of [...live.values(), ...history]) {
      const running = live.has(operation.id);
      const row = document.createElement('article');
      row.className = 'work-row';
      row.dataset.state = running ? 'active' : 'recent';
      const symbol = document.createElement('m3e-shape');
      symbol.name = running ? '6-sided-cookie' : 'circle';
      symbol.setAttribute('aria-hidden', 'true');
      symbol.className = 'job-symbol';
      symbol.innerHTML = icon(running ? 'jobs' : 'recent');
      const info = document.createElement('div');
      const name = document.createElement('strong');
      name.textContent = operation.title;
      const status = document.createElement('small');
      status.textContent = operation.status;
      info.append(name, status);
      if (running) {
        const progress = document.createElement('md-linear-progress');
        if (!Number.isFinite(operation.percent)) progress.indeterminate = true;
        else {
          progress.value = Math.max(0, Math.min(1, operation.percent / 100));
          const percent = document.createElement('span');
          percent.className = 'job-percent';
          percent.textContent = progressLabel(progress.value * 100);
          percent.setAttribute('aria-hidden', 'true');
          info.append(percent);
        }
        progress.setAttribute('aria-label', operation.title + ' progress');
        info.append(progress);
      }
      const action = document.createElement(running ? 'md-text-button' : 'md-icon-button');
      action.type = 'button';
      action.dataset.operation = operation.id;
      if (focused === operation.id) replacement = action;
      if (running) {
        action.textContent = operation.stopping ? 'Stopping…' : 'Stop';
        action.disabled = operation.stopping;
        action.onclick = () => stop(operation.id);
      } else {
        action.classList.add('icon-btn');
        action.innerHTML = icon('trash');
        action.title = 'Remove ' + operation.title + ' from activity';
        action.setAttribute('aria-label', action.title);
        action.onclick = () => {
          history = history.filter(item => item !== operation);
          persist();
          renderJobs();
        };
      }
      row.append(symbol, info, action);
      (running ? activeGroup : recentGroup).append(row);
    }
    if (replacement && !replacement.disabled) replacement.focus({ preventScroll: true });
  }
  function stop(id) {
    const operation = live.get(id);
    if (!operation || operation.stopping) return;
    const queued = operation.status.startsWith('Queued');
    operation.stopping = true;
    operation.status = 'Stopping…';
    operation.controller.abort();
    if (queued) finish(id, 'Stopped');
    else renderJobs();
  }
  document.getElementById('reading-activity-open').onclick = () => {
    readingFeedback.textContent = '';
    if (!panel.open) panel.showModal();
    renderReading();
  };
  button.onclick = async () => {
    if (!jobsPanel.open) jobsPanel.showModal();
    renderJobs();
    const bridge = window.AndroidLibraryWork;
    if (!bridge || localStorage.jobNotificationPrompted || bridge.notificationsAllowed()) return;
    localStorage.jobNotificationPrompted = 'yes';
    if (await reading.offerNotifications()) bridge.requestNotifications();
  };
  panel.addEventListener('close', () => {
    if (!panel.open) releaseCovers();
  });
  function finish(id, status) {
      const entry = live.get(id);
      if (!entry) return;
      live.delete(id);
      history.unshift({ id: crypto.randomUUID(), title: entry.title, status });
      history = history.slice(0, 20);
      persist();
      renderJobs();
  }
  function snapshot() {
    return [...live.values(), ...history].map(({id, title, status, percent, stopping}) =>
      ({ id, title, status, percent, stopping, active: live.has(id) }));
  }
  return {
    snapshot,
    dismiss(id) {
      history = history.filter(entry => entry.id !== id);
      persist();
      renderJobs();
    },
    start(id, title, status) {
      const controller = new AbortController();
      live.set(id, { id, title, status, controller });
      renderJobs();
      return controller.signal;
    },
    update(id, status, percent) {
      const entry = live.get(id);
      if (!entry || entry.stopping) return;
      Object.assign(entry, { status, percent });
      renderJobs();
    },
    finish,
    stop,
  };
}

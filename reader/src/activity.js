import { icon } from './interface.js';

export function createActivityPanel(reading) {
  const live = new Map();
  let history;
  try { history = JSON.parse(localStorage.activityHistory || '[]'); } catch { history = []; }
  const list = document.getElementById('activity-list');
  const readingList = document.getElementById('reading-activity-list');
  const readingFeedback = document.getElementById('reading-activity-feedback');
  const readingView = document.getElementById('reading-activity-view');
  const jobView = document.getElementById('job-activity-view');
  const label = document.getElementById('activity-summary');
  const panel = document.getElementById('activity-panel');
  const button = document.getElementById('activity-open');
  const readingContent = document.getElementById('reading-activity-content');
  const jobContent = document.getElementById('job-activity-content');
  const permission = document.getElementById('enable-job-notifications');
  const persist = () => { localStorage.activityHistory = JSON.stringify(history); };
  function releaseCovers() {
    for (const image of readingList.querySelectorAll('img')) URL.revokeObjectURL(image.src);
    readingList.replaceChildren();
  }
  function renderReading() {
    releaseCovers();
    const books = reading.books();
    if (!books.length) {
      const empty = document.createElement('p');
      empty.className = 'activity-empty';
      empty.textContent = 'Open a book or audiobook to add it to your reading history.';
      readingList.append(empty);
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
      const title = document.createElement('strong');
      title.textContent = book.title;
      const position = document.createElement('small');
      position.id = 'reading-position-' + book.id;
      position.textContent = reading.position(book);
      resume.setAttribute('aria-describedby', position.id);
      info.append(title, position);
      resume.append(thumbnail, info);
      resume.insertAdjacentHTML('beforeend', icon('next'));
      resume.onclick = () => {
        panel.close();
        reading.resume(book);
      };

      const toggle = document.createElement('button');
      toggle.className = 'icon-btn reading-activity-menu';
      toggle.type = 'button';
      toggle.title = 'Reading actions';
      toggle.setAttribute('aria-label', 'Reading actions for ' + book.title);
      toggle.setAttribute('aria-expanded', 'false');
      toggle.innerHTML = icon('more');
      const actions = document.createElement('div');
      actions.id = 'reading-actions-' + book.id;
      actions.className = 'reading-activity-actions';
      actions.hidden = true;
      toggle.setAttribute('aria-controls', actions.id);
      toggle.onclick = () => {
        actions.hidden = !actions.hidden;
        toggle.setAttribute('aria-expanded', String(!actions.hidden));
      };

      function addAction(symbol, caption, accessibleName, callback, message) {
        const button = document.createElement('button');
        button.type = 'button';
        button.innerHTML = icon(symbol);
        button.append(document.createTextNode(caption));
        button.setAttribute('aria-label', accessibleName);
        button.onclick = async () => {
          readingFeedback.textContent = '';
          readingFeedback.classList.remove('error');
          const controls = [...row.querySelectorAll('button')];
          for (const control of controls) control.disabled = true;
          try {
            if (!await callback(book) || !panel.open || readingContent.hidden) return;
            renderReading();
            readingFeedback.textContent = message;
            const updated = [...readingList.children].find(item => item.dataset.book === book.id);
            (updated?.querySelector('.reading-activity-menu') || readingView).focus();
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
      addAction('reset', 'Clear position', 'Clear position for ' + book.title, reading.clear, 'Saved position cleared.');
      addAction('trash', 'Remove from list', 'Remove ' + book.title + ' from reading activity', reading.remove, 'Removed from reading activity.');
      top.append(resume, toggle);
      row.append(top, actions);
      readingList.append(row);
    }
  }
  function renderJobs() {
    label.textContent = live.size ? String(live.size) : '';
    button.setAttribute('aria-label', live.size ? `Jobs, ${live.size} active` : 'Jobs');
    if (!panel.open || jobContent.hidden) return;
    const focused = document.activeElement?.dataset?.operation;
    let replacement;
    list.replaceChildren();
    if (!live.size && !history.length) {
      const empty = document.createElement('p');
      empty.className = 'activity-empty';
      empty.textContent = 'Folder imports and transcriptions appear here.';
      list.append(empty);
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
      const info = document.createElement('div');
      const name = document.createElement('strong');
      name.textContent = operation.title;
      const status = document.createElement('small');
      status.textContent = operation.status;
      info.append(name, status);
      if (Number.isFinite(operation.percent) && running) {
        const progress = document.createElement('progress');
        progress.max = 100;
        progress.value = operation.percent;
        progress.setAttribute('aria-label', operation.title + ' progress');
        info.append(progress);
      }
      const action = document.createElement('button');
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
      row.append(info, action);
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
  permission.onclick = () => window.AndroidLibraryWork?.requestNotifications();
  function selectView(readingSelected) {
    readingView.setAttribute('aria-pressed', String(readingSelected));
    jobView.setAttribute('aria-pressed', String(!readingSelected));
    readingContent.hidden = !readingSelected;
    jobContent.hidden = readingSelected;
    if (readingSelected) renderReading();
    else {
      releaseCovers();
      permission.hidden = !window.AndroidLibraryWork || window.AndroidLibraryWork.notificationsAllowed();
      renderJobs();
    }
    panel.scrollTop = 0;
  }
  function openPanel(readingSelected) {
    readingFeedback.textContent = '';
    if (!panel.open) panel.showModal();
    selectView(readingSelected);
    (readingSelected ? readingView : jobView).focus();
  }
  document.getElementById('reading-activity-open').onclick = () => openPanel(true);
  button.onclick = () => openPanel(false);
  readingView.onclick = () => { if (readingContent.hidden) selectView(true); };
  jobView.onclick = () => { if (jobContent.hidden) selectView(false); };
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
  return {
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

const latestRelease = 'https://api.github.com/repos/h4meln/alessandria/releases/latest';
const day = 24 * 60 * 60 * 1000;
const versionPattern = /^\d{1,8}\.\d{1,8}\.\d{1,8}$/;

export function newerVersion(candidate, installed) {
  if (!versionPattern.test(candidate) || !versionPattern.test(installed)) return false;
  const current = installed.split('.').map(Number);
  const next = candidate.split('.').map(Number);
  const difference = next.findIndex((value, i) => value !== current[i]);
  return difference !== -1 && next[difference] > current[difference];
}

export function releaseVersion(release) {
  const tag = release?.tag_name;
  if (release?.draft || release?.prerelease || typeof tag !== 'string' || !tag.startsWith('v')) return;
  const version = tag.slice(1);
  if (!versionPattern.test(version) || !Array.isArray(release.assets)) return;
  if (release.assets.some(asset => asset.name === `Alessandria-${version}.apk` &&
    asset.state === 'uploaded' && asset.size > 0)) return version;
}

export function setupAppUpdates(bridge, automatic) {
  const installed = bridge?.appVersion?.();
  if (!installed || !bridge.openUpdate) return;
  const $ = id => document.getElementById(id);
  const status = $('update-status');
  const checkButton = $('check-updates');
  const download = $('download-update');
  const settings = $('settings-btn');
  $('app-updates').hidden = false;
  $('installed-version').textContent = 'Installed version ' + installed;
  let latest = localStorage.latestAppVersion;
  let timer, pending;

  function showResult() {
    const available = newerVersion(latest, installed);
    download.hidden = !available;
    settings.toggleAttribute('data-update', available);
    settings.setAttribute('aria-label', available ? 'Settings, update available' : 'Settings');
    status.textContent = available ? 'Version ' + latest + ' is available.'
      : latest ? 'You’re up to date.' : '';
  }

  // Schedule only while visible. A manual check bypasses the daily limit.
  function schedule() {
    clearTimeout(timer);
    if (!automatic || document.hidden || pending) return;
    const elapsed = Date.now() - Number(localStorage.lastAppCheck);
    const delay = elapsed >= 0 && elapsed < day ? day - elapsed : 4000;
    timer = setTimeout(() => check(true), delay);
  }

  async function check(background) {
    if (pending || (background && (!automatic || document.hidden))) return;
    clearTimeout(timer);
    const controller = new AbortController();
    pending = {controller, background};
    checkButton.disabled = true;
    status.textContent = 'Checking GitHub…';
    const timeout = setTimeout(() => controller.abort(), 12000);
    try {
      localStorage.lastAppCheck = String(Date.now());
      const response = await fetch(latestRelease, {
        signal: controller.signal, credentials: 'omit', referrerPolicy: 'no-referrer', cache: 'no-store',
      });
      if (!response.ok) throw new Error();
      const version = releaseVersion(await response.json());
      if (!version) throw new Error();
      if (pending?.controller !== controller) return;
      latest = version;
      localStorage.latestAppVersion = version;
      showResult();
    } catch {
      if (pending?.controller === controller) status.textContent = 'Couldn’t check GitHub. Try again later.';
    } finally {
      clearTimeout(timeout);
      if (pending?.controller === controller) {
        pending = undefined;
        checkButton.disabled = false;
        schedule();
      }
    }
  }

  checkButton.onclick = () => check(false);
  download.onclick = () => {
    if (newerVersion(latest, installed) && !bridge.openUpdate(latest)) {
      status.textContent = 'Couldn’t open the download. Check your browser settings.';
    }
  };
  document.addEventListener('visibilitychange', schedule);
  showResult();
  schedule();
  return {
    setAutomatic(enabled) {
      if (automatic === enabled) return;
      automatic = enabled;
      if (!enabled && pending?.background) {
        pending.controller.abort();
        pending = undefined;
        checkButton.disabled = false;
        showResult();
      }
      schedule();
    },
  };
}

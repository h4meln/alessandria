// Build reader/dist first. Uses the same browser setup as shelf-visual.mjs.
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const require = createRequire(import.meta.url);
const { chromium } = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const browser = await chromium.launch({executablePath: process.env.CHROMIUM_PATH || undefined});
try {
  const page = await browser.newPage({viewport: {width: 360, height: 740}, reducedMotion: 'reduce'});
  const errors = [];
  const requests = [];
  page.on('pageerror', error => errors.push(error.message));
  let version = '0.4.168';
  await page.route('**/*', route => {
    const url = new URL(route.request().url());
    if (url.href === 'https://api.github.com/repos/h4meln/alessandria/releases/latest') {
      requests.push(route.request().headers());
      if (!version) return route.abort();
      return route.fulfill({headers: {'access-control-allow-origin': '*'}, json: {tag_name: 'v' + version,
        assets: [{name: 'Alessandria-' + version + '.apk', size: 12345, state: 'uploaded'}]}});
    }
    if (url.origin !== 'https://alessandria.local') return route.abort();
    const file = url.pathname === '/' ? 'index.html' : url.pathname.slice(1);
    return route.fulfill({path: fileURLToPath(new URL('../dist/' + file, import.meta.url))});
  });
  await page.addInitScript(() => {
    window.downloads = [];
    window.AndroidLibraryWork = {
      setChromeTheme() {},
      appVersion: () => '0.4.167',
      openUpdate(version) { window.downloads.push(version); return true; },
    };
  });
  await page.goto('https://alessandria.local/');
  await page.locator('#settings-btn[data-update]').waitFor({timeout: 10000});
  await page.locator('#settings-btn').click();
  const toggle = page.locator('md-switch[name=automaticUpdates]');
  assert.equal(await toggle.evaluate(el => el.selected), true);
  assert.deepEqual(await page.evaluate(() => window.downloads), []);
  await page.locator('#download-update').click();
  assert.deepEqual(await page.evaluate(() => window.downloads), ['0.4.168']);
  assert.ok(await page.locator('#settings').evaluate(el => el.scrollWidth <= el.clientWidth));
  assert.equal(requests.length, 1);
  assert.equal(requests[0].referer, undefined);
  assert.equal(requests[0].cookie, undefined);
  await page.reload();
  await page.locator('#settings-btn[data-update]').waitFor();
  await page.waitForTimeout(4300);
  assert.equal(requests.length, 1);
  await page.locator('#settings-btn').click();
  await toggle.click();
  assert.equal(await page.evaluate(() => JSON.parse(localStorage.settings).automaticUpdates), false);
  await page.evaluate(() => localStorage.removeItem('lastAppCheck'));
  await page.reload();
  await page.locator('#settings-btn').click();
  assert.equal(await toggle.evaluate(el => el.selected), false);
  await page.waitForTimeout(4300);
  assert.equal(requests.length, 1);
  version = '0.4.167';
  await page.locator('#check-updates').click();
  await page.getByText('You’re up to date.').waitFor();
  assert.equal(await page.locator('#download-update').isVisible(), false);
  version = null;
  await page.locator('#check-updates').click();
  await page.getByText('Couldn’t check GitHub.', {exact: false}).waitFor();
  assert.equal(requests.length, 3);
  assert.deepEqual(errors, []);
  console.log('Daily check, foreground notification, opt-out, manual check, APK handoff and offline state passed.');
} finally {
  await browser.close();
}

import test from 'node:test';
import assert from 'node:assert/strict';
import { newerVersion, releaseVersion } from '../src/app-updates.js';

test('update checks compare all three version components numerically', () => {
  assert.ok(newerVersion('0.4.167', '0.4.99'));
  assert.ok(newerVersion('0.10.0', '0.9.200'));
  assert.ok(newerVersion('1.0.0', '0.9.200'));
  for (const version of ['0.4.9', '0.4.167', '0.3.169', '0.4.168-rc1', '0.4.168/path', '1.0']) {
    assert.equal(newerVersion(version, '0.4.167'), false);
  }
});

test('only a stable release with the matching uploaded APK can be offered', () => {
  const asset = {name: 'Alessandria-0.4.168.apk', state: 'uploaded', size: 1024};
  const valid = {tag_name: 'v0.4.168', assets: [asset]};
  assert.equal(releaseVersion(valid), '0.4.168');
  for (const changes of [{draft: true}, {prerelease: true}, {tag_name: 'v0.4.169'},
    {tag_name: 'v0.4.168-beta'}, {assets: []}, {assets: [{...asset, state: 'starter'}]},
    {assets: [{...asset, size: 0}]}, {assets: [{...asset, name: 'other.apk'}]}]) {
    assert.equal(releaseVersion({...valid, ...changes}), undefined);
  }
});

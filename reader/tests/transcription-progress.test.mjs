import test from 'node:test';
import assert from 'node:assert/strict';
import { progressLabel, transcriptionPercent } from '../src/transcription-progress.js';

test('a long audiobook visibly advances while Android still reports zero', () => {
  const label = seconds => progressLabel(transcriptionPercent(0, seconds, 12 * 3600));
  assert.equal(label(1), '<0.01%');
  assert.equal(label(12), '0.03%');
  assert.equal(label(40), '0.09%');
  assert.equal(label(68), '0.16%');
});

test('decoded time takes priority and only a finished job can show 100%', () => {
  assert.equal(transcriptionPercent(0, 3600, 7200), 50);
  assert.equal(transcriptionPercent(3, 240, NaN), 3);
  assert.equal(transcriptionPercent(14, undefined, 0), 14);
  assert.equal(transcriptionPercent(undefined, 0, Infinity), 0);
  assert.equal(progressLabel(transcriptionPercent(99, 7199.99, 7200)), '99.99%');
  assert.equal(progressLabel(transcriptionPercent(100, 8, 7)), '99.99%');
  assert.equal(progressLabel(100), '100%');
});

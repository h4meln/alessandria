// Native percent is an integer and may stay at zero for many minutes.
// Only sequentially decoded audio counts here, never a seek or a timing probe.
export function transcriptionPercent(percent, through, duration) {
  const measured = through > 0 && Number.isFinite(through) && duration > 0 && Number.isFinite(duration);
  const value = measured ? through * 100 / duration : Number.isFinite(percent) ? percent : 0;
  // Only a finished transcript can report 100%.
  return Math.max(0, Math.min(99.99, value));
}

export function progressLabel(percent) {
  if (percent > 0 && percent < .01) return '<0.01%';
  return Number(percent.toFixed(2)) + '%';
}

export function textOffsets(root) {
  const nodes = [];
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  let length = 0;
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    if (!node.length) continue;
    length += node.length;
    nodes.push({ node, end: length });
  }
  const position = (offset, endBoundary = false) => {
    let low = 0;
    let high = nodes.length - 1;
    while (low < high) {
      const mid = (low + high) >>> 1;
      if (nodes[mid].end < offset || (!endBoundary && nodes[mid].end === offset)) low = mid + 1;
      else high = mid;
    }
    const { node, end } = nodes[low];
    return [node, offset - end + node.length];
  };
  return {
    length,
    range(start, end, range = document.createRange()) {
      if (start < 0 || end <= start || end > length) return;
      range.setStart(...position(start));
      range.setEnd(...position(end, true));
      return range;
    },
  };
}

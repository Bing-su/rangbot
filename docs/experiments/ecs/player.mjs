const indexed = new WeakMap();
export function playerClone(c, id) {
  if (!indexed.has(c)) {
    indexed.set(c, new Map(c.clones.map((x) => [x.playerId, x])));
  }
  return indexed.get(c).get(id);
}

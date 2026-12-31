import { table } from "./backend.mjs";
const positions = new WeakMap();
export function lookup(snapshot, key) {
  if (!positions.has(snapshot)) {
    const actors = table();
    for (const [id, position] of snapshot) {
      actors.put({ id, position });
    }
    positions.set(snapshot, actors);
  }
  return positions.get(snapshot).get(key)?.position;
}

// Index an occurrence, never the live position of its actors.
const cache = new WeakMap();
function index(collection) {
  if (cache.has(collection)) {
    return cache.get(collection);
  }
  const result = table();
  for (const clone of collection.clones) {
    result.put({ id: clone.cloneId, clone });
  }
  for (const lock of collection.locks) {
    result.put({ ...result.get(lock.sourceId), id: lock.sourceId, lock });
  }
  for (const [order, ability] of collection.abilities.entries()) {
    result.put({ ...result.get(ability.sourceId), id: ability.sourceId, order, ability });
  }
  cache.set(collection, result);
  return result;
}
export function findAbility(collection, matches) {
  let first;
  for (const row of index(collection).abilities()) {
    if (row.ability && matches(row.ability) && (!first || row.order < first.order)) {
      first = row;
    }
  }
  return first?.ability;
}

export function playerClone(collection, id) {
  for (const row of index(collection).all()) {
    if (row.clone?.playerId === id) {
      return row.clone;
    }
  }
}
export function playerLock(collection, id) {
  for (const row of index(collection).all()) {
    if (row.lock?.playerId === id) {
      return row.lock;
    }
  }
}

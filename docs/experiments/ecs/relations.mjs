import { addComponent, addEntity, createRelation, createWorld, query } from "bitecs";
const cache = new WeakMap();
export function playerClone(collection, id) {
  let snapshot = cache.get(collection);
  if (!snapshot) {
    const world = createWorld(),
      cloneOf = createRelation(),
      players = new Map(),
      clones = [];
    for (const clone of collection.clones) {
      const actor = addEntity(world),
        player = addEntity(world);
      players.set(clone.playerId, player);
      clones[actor] = clone;
      addComponent(world, actor, cloneOf(player));
    }
    snapshot = { world, cloneOf, players, clones };
    cache.set(collection, snapshot);
  }
  const { world, cloneOf, players, clones } = snapshot;
  if (!players.has(id)) {
    return;
  }
  return clones[query(world, [cloneOf(players.get(id))])[0]];
}

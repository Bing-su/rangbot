import { World } from "miniplex";
export function table() {
  const world = new World();
  const byId = new Map();
  return {
    put(row) {
      if (byId.has(row.id)) {
        world.remove(byId.get(row.id));
      }
      byId.set(row.id, row);
      world.add(row);
    },
    get: (id) => byId.get(id),
    all: () => world,
    abilities: () => world.with("ability"),
  };
}

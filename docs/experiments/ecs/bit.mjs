import { addComponent, addEntity, createWorld, query } from "bitecs";
export function table() {
  const world = createWorld();
  const byId = new Map();
  const rows = [],
    ability = [];
  return {
    put(row) {
      const eid = byId.get(row.id) ?? addEntity(world);
      byId.set(row.id, eid);
      rows[eid] = row;
      addComponent(world, eid, rows);
      if (row.ability) {
        ability[eid] = row.ability;
        addComponent(world, eid, ability);
      }
    },
    get: (id) => rows[byId.get(id)],
    all: () => Array.from(query(world, [rows]), (id) => rows[id]),
    abilities: () => Array.from(query(world, [ability]), (id) => rows[id]),
  };
}

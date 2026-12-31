import { World } from "miniplex";
export function create() {
  const world = new World(),
    byId = new Map();
  return {
    get: (id) => byId.get(id)?.value,
    set(id, row) {
      let entity = byId.get(id);
      if (!entity) {
        entity = { id, value: row, ...row };
        byId.set(id, entity);
        world.add(entity);
      } else {
        const changed =
          Boolean(entity.position) !== Boolean(row.position) ||
          Boolean(entity.job) !== Boolean(row.job);
        entity.value = row;
        for (const field of ["position", "job"]) {
          if (row[field] === undefined) {
            delete entity[field];
          } else {
            entity[field] = row[field];
          }
        }
        if (changed) {
          world.reindex(entity);
        }
      }
    },
    *entries(field) {
      for (const entity of world.with(field)) {
        yield [entity.id, entity.value];
      }
    },
  };
}

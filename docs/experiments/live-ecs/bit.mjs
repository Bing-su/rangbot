import { addComponent, addEntity, createWorld, query, removeComponent } from "bitecs";
export function create() {
  const world = createWorld(),
    byId = new Map(),
    ids = [],
    fields = { position: [], job: [] };
  function read(eid) {
    const row = {};
    for (const [field, values] of Object.entries(fields)) {
      if (values[eid] !== undefined) {
        row[field] = values[eid];
      }
    }
    return row;
  }
  return {
    get(id) {
      const eid = byId.get(id);
      return eid === undefined ? undefined : read(eid);
    },
    set(id, row) {
      const eid = byId.get(id) ?? addEntity(world);
      byId.set(id, eid);
      ids[eid] = id;
      for (const [field, values] of Object.entries(fields)) {
        if (values[eid] === row[field]) {
          continue;
        }
        if (row[field] === undefined) {
          removeComponent(world, eid, values);
        } else if (values[eid] === undefined) {
          addComponent(world, eid, values);
        }
        values[eid] = row[field];
      }
    },
    *entries(field) {
      for (const eid of query(world, [fields[field]])) {
        yield [ids[eid], read(eid)];
      }
    },
  };
}

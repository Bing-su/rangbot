export function create() {
  const actors = new Map();
  return {
    get: (id) => actors.get(id),
    set: (id, row) => actors.set(id, row),
    *entries(field) {
      for (const pair of actors) {
        if (pair[1][field] !== undefined) {
          yield pair;
        }
      }
    },
  };
}

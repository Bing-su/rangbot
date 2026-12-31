export function table() {
  const rows = new Map();
  return {
    put: (row) => rows.set(row.id, row),
    get: (id) => rows.get(id),
    all: () => rows.values(),
    abilities: () => rows.values(),
  };
}

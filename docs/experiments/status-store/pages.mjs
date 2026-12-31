// Copy the directory and one page. The full ID remains the key within each page.
const page = (id) => (Number.parseInt(id, 16) || 0) % 32;
class Pages {
  constructor(rows = []) {
    this.rows = rows;
  }
  get(id) {
    return this.rows[page(id)]?.get(id);
  }
  set(id, row) {
    const index = page(id);
    const next = this.rows.slice();
    next[index] = new Map(next[index]).set(id, row);
    return new Pages(next);
  }
  *[Symbol.iterator]() {
    for (const bucket of this.rows) {
      if (bucket) {
        yield* bucket;
      }
    }
  }
}
export const empty = () => new Pages();

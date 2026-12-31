class Copy {
  constructor(rows = new Map()) {
    this.rows = rows;
  }
  get(id) {
    return this.rows.get(id);
  }
  set(id, row) {
    return new Copy(new Map(this.rows).set(id, row));
  }
  [Symbol.iterator]() {
    return this.rows.entries();
  }
}
export const empty = () => new Copy();

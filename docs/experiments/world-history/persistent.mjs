import { Map } from "immutable";
const tables = new WeakMap();
function issue(table) {
  const token = Object.freeze({});
  tables.set(token, table);
  return token;
}
export const empty = () => issue(Map());
function read(token, id) {
  return tables.get(token).get(id);
}
function write(token, id, field, value) {
  const row = { ...read(token, id) };
  if (value === undefined) {
    delete row[field];
  } else {
    row[field] = value;
  }
  return issue(tables.get(token).set(id, row));
}
export const jobs = (token) =>
  Array.from(tables.get(token), ([id, row]) => [id, row.job]).filter(
    ([, job]) => job !== undefined,
  );
export const position = (token, id) => read(token, id)?.position;
export const job = (token, id) => read(token, id)?.job;
export const move = (token, id, value) => write(token, id, "position", value);
export const assign = (token, id, value) => write(token, id, "job", value);
export function clearJobs(initial) {
  let token = initial;
  for (const [id] of jobs(token)) {
    token = write(token, id, "job", undefined);
  }
  return token;
}

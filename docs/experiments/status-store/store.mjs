import { empty as initialTable } from "./backend.mjs";
const tables = new WeakMap();
function issue(table) {
  const token = Object.freeze({});
  tables.set(token, table);
  return token;
}
export const empty = () => issue(initialTable());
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
export const effects = (token, id) => read(token, id)?.effects;
export const snapshots = (token, id) => read(token, id)?.snapshots;
export const setEffects = (token, id, value) => write(token, id, "effects", value);
export const setSnapshots = (token, id, value) => write(token, id, "snapshots", value);
export function clearStatus(token, id) {
  const row = read(token, id);
  if (!row?.effects && !row?.snapshots) {
    return token;
  }
  const next = { ...row };
  delete next.effects;
  delete next.snapshots;
  return issue(tables.get(token).set(id, next));
}

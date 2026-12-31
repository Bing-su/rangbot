import { create } from "./backend.mjs";
const latest = new WeakMap();
const issue = (world) => {
  const token = Object.freeze({});
  latest.set(token, world);
  return token;
};
export const empty = () => issue(null);
const read = (token, id) => latest.get(token)?.get(id);
const materialize = (token) => latest.get(token) ?? create();
export function write(token, id, field, value) {
  const world = materialize(token);
  const row = { ...world.get(id) };
  if (value === undefined) {
    delete row[field];
  } else {
    row[field] = value;
  }
  world.set(id, row);
  return issue(world);
}
export const position = (token, id) => read(token, id)?.position;
export const job = (token, id) => read(token, id)?.job;
export const move = (token, id, value) => write(token, id, "position", value);
export const assign = (token, id, value) => write(token, id, "job", value);
export const jobs = (token) =>
  Array.from(materialize(token).entries("job"), ([id, row]) => [id, row.job]);
export function clearJobs(initial) {
  let token = initial;
  for (const [id] of jobs(token)) {
    token = write(token, id, "job", undefined);
  }
  return token;
}

import { create } from "./backend.mjs";
const frames = new WeakMap();
const newFrame = () => Object.freeze({});
export const empty = newFrame;
export function begin(frame) {
  const live = frames.get(frame);
  if (live) {
    if (live.head !== frame) {
      throw Error("Cannot advance an archived actor frame");
    }
    live.start = frame;
  }
}
function read(frame, id) {
  const live = frames.get(frame);
  if (!live) {
    return;
  }
  if (live.head === frame) {
    return live.table.get(id);
  }
  if (live.previous !== frame) {
    throw Error("Expired actor frame");
  }
  return live.undo.has(id) ? live.undo.get(id) : live.table.get(id);
}
function write(frame, id, field, value) {
  const live = frames.get(frame) ?? { head: frame, start: frame, table: create() };
  if (live.head !== frame) {
    throw Error("Cannot branch actor frame");
  }
  if (live.start) {
    live.previous = frame;
    live.start = undefined;
    live.undo = new Map();
  }
  const before = live.table.get(id);
  if (!live.undo.has(id)) {
    live.undo.set(id, before);
  }
  const row = { ...before };
  if (value === undefined) {
    delete row[field];
  } else {
    row[field] = value;
  }
  live.table.set(id, row);
  live.head = newFrame();
  frames.set(live.head, live);
  return live.head;
}
function materialize(frame) {
  const live = frames.get(frame);
  if (!live) {
    return create();
  }
  if (live.head !== frame) {
    throw Error("Cannot enumerate an archived actor frame");
  }
  return live.table;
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

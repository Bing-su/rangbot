import { create } from "./backend.mjs";

// Only the newest token owns a writable store. Older tokens point forward,
// so the live world does not keep discarded frames alive.
let getState, setState;
class Frame {
  #state;
  constructor(state) {
    this.#state = state;
    Object.freeze(this);
  }
  static {
    getState = (frame) => frame.#state;
    setState = (frame, value) => {
      frame.#state = value;
    };
  }
}
const issue = (state) => new Frame(state);
export const empty = () => issue(null);
function read(token, id) {
  let state = getState(token);
  while (state?.next) {
    if (state.id === id) {
      return state.before;
    }
    state = getState(state.next);
  }
  return state?.get(id);
}
function materialize(token) {
  const head = getState(token);
  if (!head?.next) {
    return head ?? create();
  }
  const first = new Map();
  let state = head;
  while (state.next) {
    if (!first.has(state.id)) {
      first.set(state.id, state.before);
    }
    state = getState(state.next);
  }
  const copy = create();
  for (const field of ["job", "position"]) {
    for (const [id, row] of state.entries(field)) {
      if (!first.has(id)) {
        copy.set(id, row);
      }
    }
  }
  for (const [id, row] of first) {
    if (row) {
      copy.set(id, row);
    }
  }
  setState(token, copy);
  return copy;
}
function write(token, id, field, value) {
  const world = materialize(token);
  const before = world.get(id);
  const row = { ...before };
  if (value === undefined) {
    delete row[field];
  } else {
    row[field] = value;
  }
  world.set(id, row);
  const next = issue(world);
  if (getState(token)) {
    setState(token, { id, before, next });
  }
  return next;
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

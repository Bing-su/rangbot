import { createHash } from "node:crypto";
import { setImmediate } from "node:timers/promises";

import { adapter, clock, fight, lines, prepare, world } from "./setup.mjs";
const digest = createHash("sha256");
const profile = process.argv.includes("--profile") ? await import("./profile.mjs") : undefined;
const counts = {},
  kinds = {},
  bad = {},
  alerts = {},
  outcomes = {};
let seq = 0,
  failures = 0,
  maxTasks = 0,
  state = adapter.create(fight, "sample");
function inc(d, k) {
  d[k] = (d[k] ?? 0) + 1;
}
let priorChange = 0,
  priorTime = 0;
const spans = [];
const actors = world.actors ?? world.jobs;
const tracked = [(s) => s, (s) => s.world, (s) => actors(s.world).records].map((get) => ({
  get,
  seen: new WeakSet(),
  refs: [],
  peaks: [],
}));
const emptyRecords = actors(world.empty).records;
let pendingChecks = 0,
  previousTasks = 0,
  longest = 0;
function trackTime(s, raw) {
  if (state.session.world !== s.world) {
    if (priorChange) {
      spans.push([seq - priorChange, raw.elapsedMs - priorTime]);
    }
    priorChange = seq;
    priorTime = raw.elapsedMs;
  }
}
function record(s, p, raw, outcome) {
  inc(outcomes, outcome);
  inc(counts, p?.kind);
  if (p?.event) {
    inc(kinds, p.event.kind);
  }
  for (const a of s.alerts) {
    inc(alerts, a.messageKey);
    digest.update(JSON.stringify([seq, a.messageKey, a.dueMs, a.severity, a.values]));
  }
  profile?.observe(s, seq, raw.elapsedMs, p?.event?.kind);
  failures += s.contentFailures.length;
}
function observeTasks(s, raw) {
  for (const tracker of tracked) {
    const value = tracker.get(s);
    if (value !== world.empty && value !== emptyRecords && !tracker.seen.has(value)) {
      tracker.seen.add(value);
      tracker.refs.push(new WeakRef(value));
    }
  }
  const tasks = s.logRuleTasks.length;
  for (const task of s.logRuleTasks) {
    longest = Math.max(longest, task.dueMs - raw.elapsedMs);
  }
  maxTasks = Math.max(maxTasks, tasks);
  const check = tasks > previousTasks;
  previousTasks = tasks;
  return check;
}
function step(line) {
  const raw = prepare(line, seq + 1);
  let result;
  try {
    result = adapter.step(state, raw);
  } catch (e) {
    if (e.message !== "Invalid supported ACT log line") {
      throw e;
    }
    inc(bad, line.split("|", 1)[0]);
    inc(counts, "invalid");
    return false;
  }
  seq += 1;
  const s = result.state.session,
    p = result.input.parsed;
  trackTime(s, raw);
  state = result.state;
  record(s, p, raw, result.outcome);
  return observeTasks(s, raw);
}
async function checkpoint() {
  await setImmediate();
  global.gc();
  global.gc();
  if (previousTasks) {
    pendingChecks += 1;
  }
  for (const t of tracked) {
    t.refs = t.refs.filter((r) => r.deref());
    t.peaks.push(t.refs.length);
  }
}
// A collection checkpoint must finish before the next input can overwrite the current frame.
for (const [row, line] of lines.entries()) {
  const added = step(line);
  if (added || (row + 1) % 4096 === 0) {
    // eslint-disable-next-line no-await-in-loop
    await checkpoint();
  }
}
await checkpoint();
process.stdout.write(
  JSON.stringify({
    seq,
    clamped: clock.clamped,
    counts,
    kinds,
    bad,
    alerts,
    failures,
    maxTasks,
    outcomes,
    digest: digest.digest("hex"),
  }) + "\n",
);
function stats(a) {
  const xs = a.toSorted((x, y) => x - y);
  return [0.5, 0.95, 1].map((p) => xs[Math.ceil(xs.length * p) - 1]);
}
process.stdout.write(
  JSON.stringify({
    checkpoints: tracked[0].peaks.length,
    pendingChecks,
    longest,
    survivors: tracked.map((t) => stats(t.peaks)),
    inputSpans: stats(spans.map((s) => s[0])),
    elapsedSpans: stats(spans.map((s) => s[1])),
  }) + "\n",
);
if (profile) {
  process.stdout.write(JSON.stringify(profile.report()) + "\n");
}

import { world } from "./load.mjs";
const zones = [],
  rows = [];
let seen = new WeakSet(),
  changed = 0;
function count(d, id) {
  d[id] = (d[id] ?? 0) + 1;
}
function stats(a) {
  const xs = a.toSorted((x, y) => x - y);
  return [0.5, 0.95, 1].map((p) => xs[Math.ceil(xs.length * p) - 1]);
}
function measure(s, w, at) {
  const jobs = world.jobs(w).records,
    pos = world.positions(w);
  const ids = new Set([...Object.keys(jobs), ...pos.keys()]);
  const snapshots = Object.keys(world.snapshots(w));
  for (const key of snapshots) {
    ids.add(key.split(":")[1]);
  }
  const entries = Object.values(world.effects(w)),
    per = {},
    active = {};
  for (const o of entries) {
    const id = o.event.targetId;
    ids.add(id);
    count(per, id);
    if (o.event.kind === "GainsEffect" && at - o.elapsedMs < o.event.durationMs) {
      count(active, id);
    }
  }
  return {
    rows: ids.size,
    unremoved: Object.values(jobs).filter((j) => !j.removed).length,
    stored: entries.length,
    targets: Object.keys(per).length,
    maxTarget: Math.max(0, ...Object.values(per)),
    active: Object.values(active).reduce((a, b) => a + b, 0),
    maxActive: Math.max(0, ...Object.values(active)),
    lists: snapshots.length,
    tasks: s.logRuleTasks.length,
  };
}
export function observe(s, seq, at, kind) {
  if (kind === "zone") {
    zones.push({ start: seq, peak: {}, inputs: 0 });
  }
  const w = s.world;
  if (!seen.has(w)) {
    seen.add(w);
    changed += 1;
  }
  const zone = zones.at(-1);
  if (!zone) {
    return;
  }
  zone.inputs += 1;
  const values = measure(s, w, at);
  for (const [k, v] of Object.entries(values)) {
    zone.peak[k] = Math.max(zone.peak[k] ?? 0, v);
  }
  rows.push(values);
}
export function report() {
  return {
    zones,
    distribution: Object.fromEntries(
      Object.keys(rows[0]).map((k) => [k, stats(rows.map((row) => row[k]))]),
    ),
    changed,
  };
}

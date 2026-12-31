import assert from "node:assert/strict";

import { world as w } from "./load.mjs";
const hex = (n) => n.toString(16).toUpperCase();
const median = (values) => values.toSorted((a, b) => a - b)[Math.floor(values.length / 2)];
function workload(actors, slots, stride, count, exact = false) {
  const ids = Array.from({ length: actors }, (_, i) => hex(0x10000000 + i * stride));
  const events = Array.from({ length: count }, (_, n) => {
    const targetId = ids[n % actors],
      effectId = hex(0xe00 + (Math.floor(n / actors) % slots));
    return {
      kind: "GainsEffect",
      targetId,
      effectId,
      sourceId: "40000001",
      count: "01",
      durationMs: 10000,
    };
  });
  return function run(retain) {
    let state = w.empty;
    const frames = [];
    let sequence = 0;
    for (const event of events) {
      sequence += 1;
      state = w.observeActor(state, event, { sequence, elapsedMs: sequence });
      const q = w.queries(state, sequence);
      const observation = exact
        ? q.statusEffect(event).observation
        : q.latestStatusApplication(event.targetId, [event.effectId]);
      assert.equal(observation.sequence, sequence);
      if (retain) {
        frames.push(state);
      }
    }
    return retain ? frames : state;
  };
}
function collect() {
  global.gc();
  global.gc();
  return process.memoryUsage().heapUsed;
}
function retained(run, keep) {
  const start = collect();
  const result = run(keep);
  const size = collect() - start;
  assert.ok(keep ? result.at(-1) : result);
  return size / 1024;
}
for (const [actors, slots, stride, exact] of [
  [8, 4, 1],
  [64, 4, 1],
  [256, 4, 1],
  [64, 4, 32],
  [1, 128, 1],
  [64, 4, 1, true],
]) {
  const run = workload(actors, slots, stride, 1024, exact);
  run(false);
  const times = Array.from({ length: 5 }, () => {
    const start = performance.now();
    run(false);
    return performance.now() - start;
  });
  process.stdout.write(
    [exact ? "exact" : "latest", actors, slots, stride, median(times).toFixed(2)].join(" ") + "\n",
  );
}
const run = workload(64, 4, 1, 1024);
for (const keep of [false, true]) {
  retained(run, keep);
  const sizes = Array.from({ length: 5 }, () => retained(run, keep));
  process.stdout.write(
    [
      keep ? "all" : "last",
      Math.round(median(sizes)),
      Math.round(Math.min(...sizes)),
      Math.round(Math.max(...sizes)),
    ].join(" ") + " KiB\n",
  );
}

import assert from "node:assert/strict";
const world = await import(process.cwd() + "/src/engine/world/WorldState.res.js");
const id = (i) => (0x40000000 + i).toString(16).toUpperCase();
const event = (i, n, kind = "ActorMove") => ({
  id: id(i),
  kind,
  job: "17",
  x: n,
  y: 2,
  z: 0,
  heading: 0,
});
const step = (s, e, n) => world.observeActor(s, e, { elapsedMs: n, sequence: n });
const query = (s, i, n) => world.queries(s, n).actorPosition(id(i), { maxAgeMs: 100 });
const state = step(world.empty, event(0, 1, "AddedCombatant"), 1);
const snapshot = world.queries(state, 1);
const moved = step(state, event(0, 2), 2);
const removed = step(moved, event(0, 3, "RemovedCombatant"), 3);
const next = step(removed, { ...event(0, 4, "AddedCombatant"), job: "13" }, 4);
const branch = step(moved, event(1, 5, "AddedCombatant"), 5);
const sibling = step(moved, event(0, 6), 6);
assert.equal(snapshot.actorPosition(id(0), { maxAgeMs: 100 }).observation.event.x, 1);
assert.equal(snapshot.actor(id(0)).job().observation.job, 23);
assert.equal(query(moved, 0, 2).observation.event.x, 2);
assert.equal(query(removed, 0, 3).kind, "invalidated");
assert.equal(query(branch, 0, 5).observation.event.x, 2);
assert.equal(query(sibling, 0, 6).observation.event.x, 6);
assert.equal(query(sibling, 1, 6).kind, "unobserved");
assert.equal(query(next, 1, 6).kind, "unobserved");
assert.equal(world.queries(next, 4).actor(id(0)).job().observation.job, 19);
assert.equal(world.queries(branch, 5).actor(id(0)).generation, 1);
assert.equal(world.queries(next, 4).actor(id(0)).generation, 4);
assert.equal(query(world.empty, 0, 0).kind, "unobserved");
for (const size of [8, 64, 256]) {
  const inputs = Array.from({ length: 4096 }, (_, i) => event(i % size, i));
  function run() {
    let s = world.empty;
    for (let i = 0; i < size; i += 1) {
      s = step(s, event(i, i, "AddedCombatant"), i);
    }
    const start = performance.now();
    let total = 0;
    for (const e of inputs) {
      s = step(s, e, size + e.x);
      total += query(s, e.x % size, size + e.x).observation.event.x;
    }
    assert.equal(total, 4095 * 2048);
    return performance.now() - start;
  }
  run();
  const samples = Array.from({ length: 7 }, run).toSorted((a, b) => a - b);
  process.stdout.write(size + " " + samples[3].toFixed(2) + " ms\n");
}
// A retained view queries an actor untouched by the subsequent movement stream.
for (const depth of [8, 4096, 32768]) {
  const old = step(world.empty, event(0, 1, "AddedCombatant"), 1);
  let latest = old;
  for (let n = 2; n < depth + 2; n += 1) {
    latest = step(latest, event(1, n), n);
  }
  const view = world.queries(old, 1);
  const startCold = performance.now();
  assert.equal(view.actorPosition(id(0), { maxAgeMs: 1 }).observation.event.x, 1);
  const cold = performance.now() - startCold;
  const times = Array.from({ length: 5 }, () => {
    const start = performance.now();
    for (let i = 0; i < 100; i += 1) {
      assert.equal(view.actorPosition(id(0), { maxAgeMs: 1 }).observation.event.x, 1);
    }
    return performance.now() - start;
  });
  assert.equal(query(latest, 1, depth + 1).observation.event.x, depth + 1);
  process.stdout.write(
    "history " +
      depth +
      " cold " +
      cold.toFixed(3) +
      " warm100 " +
      times.toSorted((a, b) => a - b)[2].toFixed(2) +
      " ms\n",
  );
}

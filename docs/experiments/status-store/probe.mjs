import assert from "node:assert/strict";

import { load, world } from "./load.mjs";
const control = await load(process.cwd() + "/../control");
const id = (i) => (0x10000000 + i).toString(16);
const effect = (i, s = 0, k = "E22") => ({
  kind: "GainsEffect",
  targetId: id(i),
  effectId: k,
  sourceId: id(s + 20),
  count: "01",
  durationMs: 15,
});
const families = ["StatusEffect", "StatusList3", "StatusEffectListForay3"];
const events = [
  effect(0),
  effect(0),
  effect(0, 1),
  effect(0, 0, "E23"),
  { ...effect(0, 0, "E23"), kind: "LosesEffect" },
  { ...effect(0, 0, "E23"), kind: "LosesEffect" },
  { ...effect(1), kind: "LosesEffect" },
  ...families.map((kind) => ({ kind, id: id(0), targetId: id(0) })),
  { kind: "RemovedCombatant", id: id(0) },
  { kind: "AddedCombatant", id: id(0), job: "17", x: 1, y: 2, z: 0, heading: 1 },
  effect(0),
];
function exercise(w) {
  const initial = w.observePlayer(w.empty, id(0), { sequence: 0, elapsedMs: 0 });
  const states = [initial];
  for (let n = 1; n <= 512; n += 1) {
    const i = n % 5;
    let event = events[n - 1] ?? effect(i, n % 2, n % 3 ? "E22" : "E23");
    if (n > events.length) {
      if (n % 17 === 0) {
        event = { kind: "CombatantMemory", change: "Remove", id: id(i) };
      } else if (n % 13 === 0) {
        event = { kind: "AddedCombatant", id: id(i), job: "17", x: n, y: 1, z: 0, heading: 1 };
      } else if (n % 7 === 0) {
        event = { kind: families[n % 3], targetId: id(i), id: id(i) };
      } else if (n % 4 === 0) {
        event = { ...event, kind: "LosesEffect" };
      }
    }
    const parent = n % 31 === 0 ? n - 27 : n - 1;
    const previous = states[parent];
    const next = w.observeActor(previous, event, { sequence: n, elapsedMs: n });
    if (n === 6) {
      assert.equal(next, previous);
    }
    states.push(next);
  }
  return states;
}
const original = exercise(control);
const candidate = exercise(world);
function view(w, s, n) {
  const q = w.queries(s, n);
  return [
    q.currentPlayerEffect(["E22", "E23"]),
    ...Array.from({ length: 5 }, (_, i) => [
      q.actor(id(i)).job(30),
      q.actor(id(i)).generation,
      q.actorPosition(id(i), { maxAgeMs: 20 }),
      q.latestStatusApplication(id(i), ["E22", "E23"]),
      ...families.map((f) => q.statusSnapshot(id(i), f)),
      ...[effect(i), effect(i, 1), effect(i, 0, "E23")].flatMap((e) => [
        q.statusEffect(e),
        q.statusEffect(e, 1),
      ]),
    ]),
  ];
}
for (const [n, s] of original.entries()) {
  for (const time of [n, n + 15]) {
    assert.deepEqual(view(world, candidate[n], time), view(control, s, time), "frame " + n);
  }
}
assert.equal(
  world.queries(candidate[2], 2).statusEffect(effect(0), 1).kind,
  "differentApplication",
);
assert.equal(world.queries(candidate[5], 5).currentPlayerEffect(["E22", "E23"]), undefined);
assert.equal(world.queries(candidate[7], 7).statusEffect(effect(1)).kind, "unpairedRemoval");
for (const family of families) {
  assert.ok(world.queries(candidate[10], 10).statusSnapshot(id(0), family));
  assert.equal(world.queries(candidate[11], 11).statusSnapshot(id(0), family), undefined);
}
process.stdout.write("513 frames x 2 times x 5 actors agree\n");

import assert from "node:assert/strict";
const root = process.cwd() + "/src/engine/world/";
const world = await import(root + "WorldState.res.js");
const { candidates } = await import(root + "store.mjs");
const id = (i) => (0x40000000 + i).toString(16).toUpperCase();
let state = world.empty;
function receive(kind, i, n) {
  state = world.observeActor(
    state,
    { kind, id: id(i), job: "17", x: n, y: 1, z: 0 },
    { elapsedMs: n, sequence: n },
  );
}
function check(n, raw, available) {
  const ids = candidates(world.jobs(state).records).toSorted();
  assert.deepEqual(ids, raw.map(id));
  const view = world.queries(state, n);
  const current = ids.filter(
    (actor) =>
      view.actor(actor).job(30).kind === "available" &&
      view.actorPosition(actor, { maxAgeMs: 20 }).kind === "available",
  );
  assert.deepEqual(current, available.map(id));
}
receive("ActorMove", 0, 1);
check(1, [], []);
receive("AddedCombatant", 1, 2);
check(2, [1], [1]);
receive("AddedCombatant", 2, 3);
check(3, [1, 2], [1, 2]);
receive("RemovedCombatant", 1, 4);
check(4, [1, 2], [2]);
check(25, [1, 2], []);
state = world.clearPlayer(state, "lostOrReplaced");
check(26, [], []);
receive("AddedCombatant", 2, 27);
check(27, [2], [2]);
process.stdout.write("7 membership checks agree\n");

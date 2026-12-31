import assert from "node:assert/strict";
const load = (dir) => import(process.cwd() + "/" + dir + "/src/engine/world/WorldState.res.js");
const current = await load(".");
const baseline = await load("../control");
const id = (i) => (0x40000000 + i).toString(16).toUpperCase();
function advance(w, s, n) {
  const receipt = { elapsedMs: n, sequence: n };
  const i = (n * 7) % 11;
  const actor = { id: id(i), x: n, y: i, z: 0, heading: 1 };
  if (n % 97 === 0) {
    return w.clearPlayer(s, "lostOrReplaced");
  }
  if (n % 53 === 0) {
    return w.withdrawRoster(s, receipt, undefined);
  }
  if (n % 17 === 0) {
    return w.observe(
      s,
      { ...receipt, kind: "overlayEvent" },
      {
        event: {
          type: "PartyChanged",
          party: [
            { id: id(i), job: 23 },
            { id: id((i + 1) % 11), job: 19 },
          ],
        },
      },
    );
  }
  let kind = n % 5 === 0 ? "AddedCombatant" : "ActorMove";
  if (n % 13 === 0) {
    kind = "RemovedCombatant";
  }
  return w.observeActor(s, { ...actor, kind, job: n % 2 ? "17" : "13" }, receipt);
}
function view(w, s, n) {
  const q = w.queries(s, n);
  return Array.from({ length: 11 }, (_, i) => {
    const a = q.actor(id(i));
    return [a.job(30), a.generation, q.actorPosition(id(i), { maxAgeMs: 20 })];
  });
}
function exercise(w) {
  const states = [w.empty];
  for (let n = 1; n <= 512; n += 1) {
    const parent = n % 31 === 0 ? n - 27 : n - 1;
    states.push(advance(w, states[parent], n));
  }
  return states.map((state, n) => view(w, state, n));
}
const expected = exercise(baseline),
  actual = exercise(current);
for (const [i, value] of expected.entries()) {
  assert.deepEqual(actual[i], value, "frame " + i);
}
process.stdout.write("513 frames x 11 actors agree\n");

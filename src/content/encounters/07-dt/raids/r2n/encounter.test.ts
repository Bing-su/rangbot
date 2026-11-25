import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r2n");
if (registration === undefined) {
  throw new Error("Missing R2N registration");
}
const cast = (
  sequence: number,
  atMs: number,
  id: string,
  name = "Honey B. Lovely",
  target = { id: "E0000000", name: "" },
) => combatInput.log(sequence, atMs, combatInput.cast(id, { id: "40000001", name }, target));
const run = (inputs: readonly Record<string, InputFixture>[]) =>
  runEncounter(registration.encounter, [combatInput.zone(1, 0, "4CB"), ...inputs]);

it.each([
  ["9164", "global.aoe", "info"],
  ["9B39", "global.sides", "alert"],
  ["9B3B", "global.sides", "alert"],
  ["9B3A", "getUnder", "info"],
  ["9B3C", "getUnder", "info"],
  ["9173", "awayFromFront", "alert"],
  ["917A", "global.spread", "info"],
  ["9AC1", "global.getOut", "alert"],
  ["917B", "global.aoe", "info"],
  ["9B8D", "stacks", "info"],
])("preserves %s wording, priority and source matching", (id, messageKey, severity) => {
  for (const name of ["Honey B. Lovely", "허니 B. 러블리"]) {
    const { session: current } = run([cast(2, 100, id, name)]);
    expect(current.alerts).toMatchObject([
      { messageKey, speechKey: messageKey, severity, durationMs: 3000 },
    ]);
    expect(current.contentFailures).toEqual([]);
  }
  expect(run([cast(2, 100, id, "Unrelated")]).session.alerts).toEqual([]);
});

it.each([
  ["9167", "global.tankBusterOnYou", "global.tankBusterOnPlayer", "global.tankBuster", "info"],
  ["9170", "global.stackOnYou", "global.stackOnPlayer", "global.stackMarker", "alert"],
])("keeps self, other and absent targets distinct for %s", (id, self, other, missing, severity) => {
  const player = combatInput.log(2, 0, "ChangePrimaryPlayer 02:10FF0001:Player");
  expect(
    run([player, cast(3, 100, id, undefined, { id: "10FF0001", name: "Player" })]).session.alerts,
  ).toMatchObject([{ messageKey: self, severity: "alert" }]);
  expect(
    run([player, cast(3, 100, id, undefined, { id: "10FF0002", name: "Player" })]).session.alerts,
  ).toMatchObject([{ messageKey: other, severity, values: { player: "Player" } }]);
  expect(run([cast(2, 100, id)]).session.alerts).toMatchObject([{ messageKey: missing }]);
});

it.each([
  ["917A", 5000],
  ["9B8D", 1000],
] as const)("suppresses duplicate %s until the exact deadline", (id, duration) => {
  const { frames } = run([
    cast(2, 100, id),
    cast(3, 100 + duration - 1, id),
    cast(4, 100 + duration, id),
  ]);
  expect(frames[1]?.alerts).toHaveLength(1);
  expect(frames[2]?.alerts).toEqual([]);
  expect(frames[3]?.alerts).toHaveLength(1);
});

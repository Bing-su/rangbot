import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

import { type ManaState, type SphereElement, solveMana } from "./mana-model";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find((entry) => entry.id === "dt-raid-r12s");
if (registration === undefined) {
  throw new Error("Missing R12S registration");
}
const boss = { id: "40000001", name: "Lindwurm" };
const add = (id: string, npc: string) =>
  `AddCombatant 03:${id}:Mana Sphere:0:64:0000:0::0:${npc}:1:1:0:0:0:0:90:100:0:0`;
const position = (id: string, x: number) => `264 108:${id}:B4FD:00000001:1:${x}:100:0:0:E0000000`;
const first = "40000010";
const second = "40000011";

it.each([
  ["water", "fire", "E"],
  ["water", "lightning", "E"],
  ["fire", "wind", "W"],
] as const)("solves close %s/%s evidence independently of arrival order", (one, two, blackHole) => {
  const spheres = {
    first: { element: one, point: { x: 84, y: 100 } },
    second: { element: two, point: { x: 86, y: 100 } },
  } satisfies ManaState["spheres"];
  expect(solveMana(spheres)).toMatchObject({ popSide: "E", blackHole });
  expect(solveMana({ second: spheres.second, first: spheres.first })).toEqual(solveMana(spheres));
});

it.each([
  ["water", "wind"],
  ["fire", "lightning"],
  ["lightning", "wind"],
  ["fire", "fire"],
] as const)("declines contradictory close %s/%s evidence", (one, two) => {
  expect(
    solveMana({
      first: { element: one, point: { x: 84, y: 100 } },
      second: { element: two, point: { x: 86, y: 100 } },
    }),
  ).toBeUndefined();
});

it("preserves source rounding at the close-distance boundary and requires one platform", () => {
  const secondSphere = { element: "fire" as SphereElement, point: { x: 86, y: 100 } };
  expect(
    solveMana({ first: { element: "water", point: { x: 83.51, y: 100 } }, second: secondSphere }),
  ).toBeDefined();
  expect(
    solveMana({ first: { element: "water", point: { x: 83.5, y: 100 } }, second: secondSphere }),
  ).toBeUndefined();
  expect(
    solveMana({ first: { element: "water", point: { x: 104, y: 100 } }, second: secondSphere }),
  ).toBeUndefined();
});

it.each(["alpha", "beta"] as const)(
  "remembers the %s shape plan for black-hole and movement followups",
  async (mutation) => {
    const { frames, session: current } = runEncounter(registration.encounter, [
      combatInput.zone(1, 0, "52F"),
      combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
      combatInput.log(
        3,
        1,
        combatInput.gain(mutation === "alpha" ? "12A1" : "12A3", boss, {
          id: "10000001",
          name: "Player",
        }),
      ),
      combatInput.log(4, 2, add(first, "19206")),
      combatInput.log(5, 3, add(second, "19209")),
      combatInput.log(6, 100, position(first, 84)),
      combatInput.log(7, 101, position(first, 84)),
      combatInput.log(8, 150, position(second, 86)),
      combatInput.log(9, 200, combatInput.action("B4FD", { id: first, name: "Mana Sphere" })),
      combatInput.tick(10, 400),
      combatInput.log(11, 500, combatInput.action("B507", boss)),
      combatInput.log(12, 600, combatInput.action("B501", boss)),
    ]);
    expect(frames[9]?.alerts).toMatchObject([
      {
        messageKey: `manaShapes${mutation}Plan`,
        durationMs: 8300,
        values: { popSide: "E", blackHole: "E" },
      },
    ]);
    expect(frames[10]?.alerts).toMatchObject([
      { messageKey: `manaBlackHole${mutation}Plan`, durationMs: 15000 },
    ]);
    expect(current.alerts).toMatchObject([{ messageKey: "manaMovePlan", values: { next: "W" } }]);
    const i18n = await content.createI18n("ko", registration.catalogs);
    const shapeAlert = frames[9]?.alerts[0];
    expect(
      content.translate(i18n, shapeAlert?.messageKey ?? "missing", { values: shapeAlert?.values }),
    ).toMatchObject({ kind: "translated" });
    expect(current.contentFailures).toEqual([]);
  },
);

it("does not turn repeated position packets for one sphere into a two-sphere plan", () => {
  const { session: current } = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
    combatInput.log(3, 1, combatInput.gain("12A1", boss, { id: "10000001", name: "Player" })),
    combatInput.log(4, 2, add(first, "19206")),
    combatInput.log(5, 100, position(first, 84)),
    combatInput.log(6, 101, position(first, 84)),
    combatInput.log(7, 200, combatInput.action("B4FD", { id: first, name: "Mana Sphere" })),
    combatInput.tick(8, 400),
  ]);
  expect(current.sharedState).toMatchObject({ mana: { plan: null } });
  expect(current.alerts).toMatchObject([{ messageKey: "manaShapesalpha" }]);
});

it("does not select beta instructions without a personal mutation observation", () => {
  const { session: current } = runEncounter(registration.encounter, [
    combatInput.zone(1, 0, "52F"),
    combatInput.log(2, 1, combatInput.cast("B52B", boss)),
  ]);
  expect(current.alerts).toEqual([]);
  expect(current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});

it.each([
  ["12A1", "alpha", "B52B", "Near", "칼끝딜"],
  ["12A1", "alpha", "B52C", "Far", "밑으로 이동"],
  ["12A3", "beta", "B52B", "Near", "베타"],
  ["12A3", "beta", "B52C", "Far", "베타"],
] as const)(
  "keeps personal %s %s/%s display and speech separate",
  async (effect, mutation, ability, distance, spoken) => {
    const { session: current } = runEncounter(registration.encounter, [
      combatInput.zone(1, 0, "52F"),
      combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
      combatInput.log(3, 1, combatInput.gain(effect, boss, { id: "10000001", name: "Player" })),
      combatInput.log(4, 100, combatInput.cast(ability, boss)),
    ]);
    const key = `manaNetherworld${mutation}${distance}`;
    expect(current.alerts).toMatchObject([
      { messageKey: key, speechKey: `${key}Speech`, severity: "alert", dueMs: 100 },
    ]);
    const i18n = await content.createI18n("ko", registration.catalogs);
    expect(content.translate(i18n, `${key}Speech`).text).toContain(spoken);
    expect(current.contentFailures).toEqual([]);
  },
);

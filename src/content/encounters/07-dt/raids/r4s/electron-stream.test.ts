import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import {
  r4sBoss as boss,
  r4sPlayer as player,
  r4sHit,
  r4sInputs,
} from "$project/tests/helpers/r4s";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const run = (events: readonly (readonly [number, string | null])[], strategy = "none") =>
  runEncounter(registration.encounter, r4sInputs(events), "r4s", {
    logLanguage: "unknown",
    options: { "dt-raid-r4s.ionCluster": strategy },
  });
const job = (id: number) => `261 105:Change:10000001:Job:${id}`;
const gain = (id: string) => combatInput.gain(id, boss, player);
const cast = (id: string) => combatInput.cast(id, boss);
const other = { id: "10000002", name: "Other Player" };
const hit = (id: string) => r4sHit(id, player);

it.each([
  ["FA0", "95D6", "S"],
  ["FA0", "95D7", "N"],
  ["FA1", "95D6", "N"],
  ["FA1", "95D7", "S"],
])("uses %s with %s to call %s for tanks and non-tanks", (effect, ability, move) => {
  for (const [jobId, messageKey] of [
    [19, "streamTank"],
    [24, "streamOther"],
    [23, "streamOther"],
  ] as const) {
    expect(
      run([
        [100, job(jobId)],
        [200, gain(effect)],
        [300, cast(ability)],
      ]).session.alerts,
    ).toMatchObject([{ messageKey, severity: "alert", values: { move } }]);
  }
});
it("compares each stream to the previous safe side and updates after swapping", () => {
  const result = run([
    [100, job(19)],
    [200, gain("FA1")],
    [300, cast("95D6")],
    [400, gain("FA2")],
    [500, cast("95D6")],
    [600, cast("95D7")],
    [700, cast("95D7")],
  ]);
  expect(result.frames.slice(-3).map(({ alerts }) => alerts)).toMatchObject([
    [{ severity: "info", values: { move: "stay" } }],
    [{ severity: "alert", values: { move: "swap" } }],
    [{ severity: "info", values: { move: "stay" } }],
  ]);
});
it("uses an absolute direction after a cold start with no previous stream", () => {
  const result = run([
    [100, job(19)],
    [200, gain("FA1")],
    [300, gain("FA2")],
    [400, cast("95D6")],
  ]);
  expect(result.session.alerts).toMatchObject([{ values: { move: "N" } }]);
});
it.each([false, true])("does not invent stream color or role (role observed: %s)", (hasRole) => {
  const result = run([
    [100, hasRole ? job(19) : gain("FA1")],
    [200, cast("95D6")],
  ]);
  expect(result.session.alerts).toEqual([]);
  expect(result.session.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it("does not let wall-boss ion debuffs overwrite the door-boss color", () => {
  const result = run([
    [100, job(19)],
    [200, gain("FA1")],
    [300, cast("95F2")],
    [400, gain("FA0")],
    [500, cast("95D6")],
  ]);
  expect(result.session.alerts).toMatchObject([{ values: { move: "N" } }]);
});
it.each(["FA2", "FA3", "FA4", "FA5", "FA6"])(
  "keeps %s basic guidance independent of role",
  (effect) => {
    expect(run([[100, gain(effect)]]).session.alerts).toMatchObject([
      { messageKey: `conductor.none.${effect}`, durationMs: 5000 },
    ]);
  },
);
it.each(["FA4", "FA5"])("chooses DN %s positions from observed roles", (effect) => {
  for (const [jobId, suffix] of [
    [19, "Support"],
    [24, "Support"],
    [23, "Dps"],
  ] as const) {
    expect(
      run(
        [
          [100, job(jobId)],
          [200, gain(effect)],
        ],
        "DN",
      ).session.alerts,
    ).toMatchObject([{ messageKey: `conductor.DN.${effect}${suffix}` }]);
  }
  expect(run([[100, gain(effect)]], "DN").session.alerts).toEqual([]);
});
it.each(["FA2", "FA3", "FA6"])("keeps DN %s guidance when it does not depend on role", (effect) => {
  expect(run([[100, gain(effect)]], "DN").session.alerts).toMatchObject([
    { messageKey: `conductor.DN.${effect}` },
  ]);
});
it("resets the seven-hit counter on the next wave and suppresses duplicate target hits", () => {
  const result = run([
    [100, hit("90FE")],
    [101, hit("90FE")],
    [3100, hit("98CD")],
    [6100, hit("98CD")],
    [9100, hit("98CD")],
    [30000, hit("90FE")],
    [33000, hit("98CD")],
    [36000, hit("98CD")],
  ]);
  const warnings = result.frames.filter(({ alerts }) =>
    alerts.some(({ messageKey }) => messageKey === "global.spread"),
  );
  expect(warnings.map(({ elapsedMs }) => elapsedMs)).toEqual([6100, 36000]);
});
it("keeps the spread ordinal unknown until the initial Field hit is observed", () => {
  const result = run([
    [100, hit("98CD")],
    [3100, hit("98CD")],
    [6100, hit("98CD")],
  ]);
  expect(result.alerts).toEqual([]);
  result.log(10000, hit("90FE"));
  result.log(13000, hit("98CD"));
  expect(result.log(16000, hit("98CD")).alerts).toMatchObject([
    { messageKey: "global.spread", dueMs: 16000, durationMs: 3000, severity: "info" },
  ]);
  result.log(17000, "Director 21:80034E6C:4000000F:4D0:00:00:00");
  result.log(20000, hit("98CD"));
  result.log(23000, hit("98CD"));
  expect(result.log(26000, hit("98CD")).alerts).toEqual([]);
});

it("collects a late self target by actor ID and consumes each conduction group", () => {
  const result = run([
    [100, r4sHit("98CE", { ...other, name: player.name })],
    [200, r4sHit("98CE", player, boss, true)],
    [300, null],
    [2000, r4sHit("98CE", other)],
    [2200, null],
  ]);
  expect(result.frames[4]?.alerts).toMatchObject([{ messageKey: "fieldBehind" }]);
  expect(result.session.alerts).toEqual([]);
});
it.each([
  ["95D2", "rollEast"],
  ["95D3", "rollWest"],
  ["98D3", "fieldDodge"],
])("reacts to resolution %s", (ability, messageKey) => {
  expect(run([[100, r4sHit(ability, player)]]).session.alerts).toMatchObject([{ messageKey }]);
});
it("keeps Wicked Jolt self, off-tank and non-tank priorities distinct", () => {
  expect(run([[100, combatInput.cast("95F0", boss, player)]]).session.alerts).toMatchObject([
    { messageKey: "global.tankBusterOnYou", severity: "alert" },
  ]);
  expect(
    run([
      [100, job(19)],
      [200, combatInput.cast("95F0", boss, other)],
    ]).session.alerts,
  ).toMatchObject([{ messageKey: "tankSwap", severity: "alarm" }]);
  expect(
    run([
      [100, job(23)],
      [200, combatInput.cast("95F0", boss, other)],
    ]).session.alerts,
  ).toMatchObject([
    { messageKey: "global.tankBusterOnPlayer", severity: "alert", values: { player: other.name } },
  ]);
});

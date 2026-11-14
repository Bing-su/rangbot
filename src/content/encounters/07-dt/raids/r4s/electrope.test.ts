import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import {
  r4sBoss as boss,
  r4sPlayer as player,
  r4sHit,
  r4sInputs,
  r4sMine,
  r4sMineEvents,
} from "$project/tests/helpers/r4s";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const run = (events: readonly (readonly [number, string | null])[]) =>
  runEncounter(registration.encounter, r4sInputs(events));
const cast = (id: string) => combatInput.cast(id, boss);
const condenser = (seconds: number, target = player) =>
  combatInput.gain("F9F", boss, target, "00", seconds);
const hit = () => r4sHit("9786", player);

it("does not label a cut-start Electrope Edge as the opening cardinals", () => {
  const result = run([
    [0, "260 104:1:1:1:1"],
    [100, cast("95C5")],
  ]);
  expect(result.session.alerts).toEqual([]);
  expect(result.session.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});

it("keeps immediate opening guidance after an observed pull", () => {
  const result = run([
    [0, "260 104:1:0:1:1"],
    [10, "260 104:1:1:1:1"],
    [100, cast("95C5")],
  ]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "electropeCardinals", dueMs: 100, durationMs: 3000 },
  ]);
});

it("recovers player guidance from mines even without their opening cast or resolution", () => {
  const result = run([
    [100, r4sMine("40000010", 90, 90)],
    [1000, cast("95C5")],
  ]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "electropeProtean", dueMs: 1000, durationMs: 3000 },
  ]);
});

it.each([
  ["95EC", "NW"],
  ["95ED", "NE"],
])("combines %s with one-hit mines and a late star status", (spark, dir) => {
  const result = run(r4sMineEvents(spark));
  expect(result.session.alerts).toMatchObject([
    { messageKey: "electropeMine", values: { dir, mech: "partners" } },
  ]);
  expect(result.frames.at(-2)?.alerts).toEqual([]);
});
it("does not toggle a safe mine on a duplicate single/multi-target hit", () => {
  const events = r4sMineEvents();
  events.splice(7, 0, [1001, r4sHit("95C7", { id: "40000010", name: "Electromine" }, boss, true)]);
  expect(run(events).session.alerts).toMatchObject([{ values: { dir: "NW" } }]);
});
it.each([2, 6, 9])("rejects incomplete mine evidence when observation %s is missing", (index) => {
  const events = r4sMineEvents();
  events.splice(index, 1);
  const result = run(events);
  expect(result.session.alerts).toEqual([]);
  expect(result.session.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it("does not reuse consumed mine or star evidence", () => {
  const result = run([...r4sMineEvents(), [6000, cast("95EC")], [6200, null]]);
  expect(result.session.alerts).toEqual([]);
});
it("selects the player variant on the second cast after mine evidence is consumed", () => {
  const result = run([...r4sMineEvents(), [6000, cast("95C5")]]);
  expect(result.session.alerts).toMatchObject([{ messageKey: "electropeProtean" }]);
});
it("recognizes the player phase even if the first Electrope Edge cast was missed", () => {
  const result = run([...r4sMineEvents().slice(1), [6000, cast("95C5")]]);
  expect(result.session.alerts).toMatchObject([{ messageKey: "electropeProtean" }]);
});
it.each([
  [30, "condenserShort"],
  [30.1, "condenserLong"],
])("classifies %s seconds and collects names during the initial delay", (seconds, messageKey) => {
  const result = run([
    [100, condenser(seconds)],
    [200, condenser(seconds, { id: "10000002", name: "Same Player" })],
    [300, condenser(seconds, { id: "10000002", name: "Same Player" })],
    [400, condenser(seconds === 30 ? 40 : 20, { id: "10000003", name: "Other Group" })],
    [599, null],
    [600, null],
  ]);
  expect(result.frames.at(-2)?.alerts).toEqual([]);
  expect(result.session.alerts).toMatchObject([{ messageKey, values: { same: "Same Player" } }]);
});
it.each([
  [20, 2],
  [40, 3],
])("counts observed hits plus the long-only extra stack for %s seconds", (seconds, stacks) => {
  const due = 100 + seconds * 1000 - 7000;
  const result = run([
    [100, condenser(seconds)],
    [600, null],
    [1000, hit()],
    [1001, hit()],
    [2500, hit()],
    [due - 1, null],
    [due, null],
  ]);
  expect(result.frames.at(-2)?.alerts).toEqual([]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "condenserSpread", values: { stacks } },
  ]);
});
it.each(["95EC", "95ED"])(
  "preserves the long-debuff reminder and both star choices for %s",
  (spark) => {
    for (const [star, mech] of [
      ["2F0", "partners"],
      ["2F1", "spread"],
    ]) {
      const result = run([
        [100, condenser(40)],
        [600, null],
        [1000, hit()],
        [2500, hit()],
        [3000, cast(spark)],
        [3100, combatInput.gain("B9A", boss, boss, star)],
        [3200, null],
      ]);
      expect(result.session.alerts).toMatchObject([
        {
          messageKey: "electropePlayerLong",
          values: { dir: spark === "95EC" ? "W" : "E", mech, stacks: 3 },
        },
      ]);
    }
  },
);
it("keeps available player-side guidance when the condenser observation is missing", () => {
  const result = run([
    [1000, hit()],
    [2000, cast("95EC")],
    [2200, null],
  ]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "electropePlayer", values: { dir: "W", mech: "unknown" } },
  ]);
});
it("reads the stack count at the delayed Lightning Cage reminder", () => {
  const result = run([
    [100, condenser(40)],
    [600, null],
    [1000, cast("95CE")],
    [2000, hit()],
    [3500, hit()],
    [4000, null],
  ]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "condenserReminder", values: { stacks: 3 } },
  ]);
});
it("rejects absent mine coordinates instead of inventing a quadrant", () => {
  const result = run([[100, r4sMine("40000010", "", 90)]]);
  expect(result.session.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it("discards a recycled mine's old hit evidence even if the new actor has no coordinates", () => {
  const events = r4sMineEvents();
  events.splice(11, 0, [4500, r4sMine("40000010", "", "")]);
  expect(run(events).session.alerts).toEqual([]);
});
it("matches Korean mine and boss names literally", () => {
  const events = r4sMineEvents().map(([time, line]): [number, string | null] => [
    time,
    line?.replaceAll("Electromine", "전기 지뢰").replaceAll("Wicked Thunder", "위키드 선더") ??
      null,
  ]);
  expect(run(events).session.alerts).toMatchObject([
    { messageKey: "electropeMine", values: { dir: "NW" } },
  ]);
});
it("does not add another long-debuff stack when the status is observed twice", () => {
  const result = run([
    [100, condenser(40)],
    [200, condenser(40)],
    [700, null],
    [1000, hit()],
    [2000, cast("95CE")],
    [5000, null],
  ]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "condenserReminder", values: { stacks: 2 } },
  ]);
});
it("clears the player phase and cancels expiry warnings on wipe", () => {
  const result = run([
    [100, condenser(40)],
    [600, null],
    [1000, hit()],
    [2000, "Director 21:80034E6C:4000000F:4D0:00:00:00"],
    [33100, null],
    [33200, "260 104:1:0:1:1"],
    [33300, "260 104:1:1:1:1"],
    [34000, cast("95C5")],
  ]);
  expect(result.frames.at(-4)?.alerts).toEqual([]);
  expect(result.session.alerts).toMatchObject([{ messageKey: "electropeCardinals" }]);
});

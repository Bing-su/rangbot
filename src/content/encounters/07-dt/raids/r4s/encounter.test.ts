import { combatInput } from "$project/tests/helpers/combat-input";
import { r4sBoss as boss, r4sPlayer as player, r4sInputs } from "$project/tests/helpers/r4s";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const run = (events: readonly (readonly [number, string | null])[], strategy = "none") =>
  replay.run(registration.encounter, r4sInputs(events), {
    logLanguage: "unknown",
    options: { "dt-raid-r4s.witchHunt": strategy },
  });
const cast = (id: string) => combatInput.cast(id, boss);
const bait = (count: string) => combatInput.gain("B9A", boss, boss, count);
const burst = (x: number) => `263 107:40000002:95EA:${x}:100:0:0`;

it.each([
  [89, "in"],
  [90, "out"],
  [110, "out"],
  [111, "in"],
])("derives burst safety from x=%s and consumes it after Electrifying Witch Hunt", (x, inOut) => {
  const result = run([
    [100, burst(x)],
    [200, cast("95E5")],
    [300, cast("95E5")],
  ]);
  expect(result.frames[3]?.alerts).toMatchObject([
    { messageKey: "electrifying", values: { inOut } },
  ]);
  expect(result.current.alerts).toMatchObject([{ messageKey: "spreadAvoid" }]);
});
it.each([
  ["2F6", false, "near"],
  ["2F6", true, "far"],
  ["2F7", false, "far"],
  ["2F7", true, "near"],
])("combines %s bait with forked lightning %s", (count, forked, distance) => {
  const events: [number, string | null][] = [
    [100, burst(120)],
    [200, bait(count)],
  ];
  if (forked) {
    events.push([250, combatInput.gain("24B", boss, player)]);
  }
  events.push([300, cast("95DE")], [499, null], [500, null]);
  const result = run(events);
  expect(result.frames.at(-2)?.alerts).toEqual([]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "basicWitch", values: { inOut: "in", distance } },
  ]);
});
it("does not guess basic Witch Hunt safety from absent evidence", () => {
  const result = run([
    [100, cast("95DE")],
    [300, null],
  ]);
  expect(result.current.alerts).toEqual([]);
  expect(result.current.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it.each(["95E0", "95E1"])("keeps %s reminders independent of later bait observations", (id) => {
  const result = run([
    [100, cast("95DE")],
    [300, null],
    [400, bait("2F6")],
    [1000, cast(id)],
    [1100, bait("2F7")],
    [1200, null],
    [8000, null],
    [15000, null],
    [17000, bait("2F7")],
    [18400, null],
    [21800, null],
  ]);
  const alerts = result.frames
    .flatMap((frame) => frame.alerts)
    .filter(({ messageKey }) => messageKey === "witchStep");
  expect(alerts.map(({ values }) => values?.inOut)).toEqual(
    id === "95E0" ? ["out", "in", "out", "in"] : ["in", "out", "in", "out"],
  );
  expect(alerts.map(({ values }) => values?.bait)).toEqual(["near", "far", "near", "far"]);
  expect(alerts.map(({ durationMs }) => durationMs)).toEqual([7000, 3200, 3200, 3200]);
});
it.each([
  ["2F6", ["tank", "healer", "melee", "ranged"]],
  ["2F7", ["healer", "tank", "ranged", "melee"]],
] as const)("uses DN role order for %s", (count, expected) => {
  const result = run(
    [
      [100, bait(count)],
      [1000, cast("95E1")],
      [1200, null],
      [8000, null],
      [15000, null],
      [18400, null],
      [21800, null],
    ],
    "DN",
  );
  expect(
    result.frames
      .flatMap(({ alerts }) => alerts)
      .filter(({ messageKey }) => messageKey === "witchStep")
      .map(({ values }) => values?.bait),
  ).toEqual(expected);
});
it("retains cast-derived in/out while explicitly marking absent bait unknown", () => {
  const result = run([
    [1000, cast("95E1")],
    [1200, null],
    [8000, null],
  ]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "witchStep", values: { inOut: "in", bait: "unknown" } },
  ]);
});
it("cancels pending reminders on wipe and resets burst and bait evidence", () => {
  const result = run([
    [100, burst(120)],
    [200, bait("2F6")],
    [1000, cast("95E0")],
    [1200, null],
    [2000, "Director 21:80034E6C:4000000F:4D0:00:00:00"],
    [8000, null],
    [9000, cast("95E5")],
  ]);
  expect(result.frames.at(-2)?.alerts).toEqual([]);
  expect(result.current.alerts).toMatchObject([{ messageKey: "spreadAvoid" }]);
});
it("warns for Soulshock four seconds ahead for the whole nine-second sequence", () => {
  const result = run([
    [0, "260 104:0:0:1:1"],
    [0, "260 104:0:1:1:1"],
    [371199, null],
    [371200, null],
  ]);
  expect(result.frames.at(-2)?.alerts).toEqual([]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "global.bigAoe", severity: "info", durationMs: 13000 },
  ]);
});

it("keeps every reminder's order and original due time on a late tick", () => {
  const result = run(
    [
      [100, bait("2F6")],
      [1000, cast("95E1")],
      [1200, null],
      [19000, null],
    ],
    "DN",
  );
  expect(result.current.alerts).toMatchObject([
    { messageKey: "witchStep", dueMs: 8000, values: { inOut: "in", bait: "tank" } },
    { messageKey: "witchStep", dueMs: 15000, values: { inOut: "out", bait: "healer" } },
    { messageKey: "witchStep", dueMs: 18400, values: { inOut: "in", bait: "melee" } },
  ]);
});

it("cancels the entire Witch Hunt sequence after input loss", () => {
  const result = replay.run(registration.encounter, [
    ...r4sInputs([
      [100, bait("2F6")],
      [1000, cast("95E1")],
      [1200, null],
    ]),
    { kind: "sourceLost", sequence: 6, elapsedMs: 2000 },
    combatInput.tick(7, 22000),
  ]);
  expect(result.current.alerts).toEqual([]);
});

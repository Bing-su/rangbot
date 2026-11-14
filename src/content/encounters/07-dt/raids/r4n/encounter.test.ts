import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver, runEncounter } from "$project/tests/helpers/encounter-driver";
import {
  r4nBoss as boss,
  r4nCleave as cleave,
  r4nPlayer as player,
  r4nPosition as position,
  r4nOpeningInputs,
  r4nWitch as witch,
} from "$project/tests/helpers/r4n";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";
vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r4n");
if (entry === undefined) {
  throw new Error("Missing R4N");
}
const { encounter } = entry;
const run = (events: readonly (readonly [number, string | null])[]) =>
  runEncounter(encounter, r4nOpeningInputs(events));
const cast = (id: string) => combatInput.cast(id, boss);
const gain = (count: string) => combatInput.gain("B9A", boss, boss, count);
const marker = (id: string, target = player) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`;
it.each([
  ["92AD", 3, 14400],
  ["92B0", 3, 14400],
  ["9B4F", 4, 18900],
  ["9B55", 4, 18900],
  ["9B56", 5, 23200],
  ["9B57", 5, 23200],
] as const)("collects all %s blasts before warning", (id, count, durationMs) => {
  const events: [number, string][] = [[100, cast(id)]];
  for (let index = 0; index < count; index += 1) {
    events.push([200 + index * 100, gain(index % 2 === 0 ? "2D3" : "2D4")]);
  }
  const result = run(events);
  expect(result.frames.slice(0, -1).flatMap((frame) => frame.alerts)).toEqual([]);
  expect(result.session.alerts).toMatchObject([
    {
      messageKey: `sequence${count}`,
      severity: "info",
      durationMs,
      values: { dir1: "S", dir2: "N" },
    },
  ]);
});
it("advances one blast per multi-target hit and changes severity only when changing sides", () => {
  const action = combatInput.action("92AF", boss);
  const result = run([
    [100, cast("92AD")],
    [200, gain("2D3")],
    [300, gain("2D3")],
    [400, gain("2D4")],
    [1000, action],
    [1001, action],
    [2100, action],
    [3200, action],
  ]);
  expect(result.frames[8]?.alerts).toMatchObject([
    { messageKey: "global.dirS", severity: "info", durationMs: 2000 },
  ]);
  expect(result.frames[9]?.alerts).toEqual([]);
  expect(result.frames[10]?.alerts).toMatchObject([
    { messageKey: "global.dirN", severity: "alert" },
  ]);
  expect(result.session.alerts).toEqual([]);
});
it("does not collect uninitialized statuses or keep a previous blast sequence", () => {
  const result = run([
    [100, gain("2D3")],
    [200, cast("92AD")],
    [300, gain("2D3")],
    [400, cast("9B4F")],
    [500, gain("2D4")],
    [600, gain("2D4")],
    [700, gain("2D4")],
    [800, gain("2D4")],
  ]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "sequence4", values: { dir1: "N", dir2: "N", dir3: "N", dir4: "N" } },
  ]);
});
it.each([
  ["92BC", "global.goLeft"],
  ["92BE", "global.goLeft"],
  ["92BD", "global.goRight"],
  ["92BF", "global.goRight"],
])("uses boss-relative directions for opening %s", (id, messageKey) => {
  expect(run([[100, cast(id)]]).session.alerts).toMatchObject([{ messageKey, durationMs: 7300 }]);
});
it("uses heading arriving within the clone delay and consumes an opening cleave", () => {
  const result = run([
    [100, cleave("40000002", "left")],
    [200, position("40000002", Math.PI)],
    [600, null],
    [1200, cleave("40000003", "right")],
    [1300, position("40000003", Math.PI)],
    [1700, null],
  ]);
  expect(result.frames[6]?.alerts).toMatchObject([
    { messageKey: "sequence1", values: { dir1: "E" } },
  ]);
  expect(result.session.alerts).toMatchObject([{ messageKey: "sequence1", values: { dir1: "W" } }]);
});
it("reports missing heading without inventing a clone direction", () => {
  const result = run([
    [100, cleave("40000002", "left")],
    [600, null],
    [1601, null],
  ]).session;
  expect(result.alerts).toEqual([]);
  expect(result.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});

it("acquires a clone's missing heading without extending the original warning expiry", () => {
  const test = encounterDriver({ encounter }, "r4n-heading");
  test.next({ kind: "zoneSnapshot", elapsedMs: 0, zoneId: "4CF" });
  test.log(0, "260 104:1:0:1:1");
  test.log(0, "260 104:1:1:1:1");
  test.log(50, "261 105:Change:40000002:PosX:100:PosY:100:PosZ:0");
  test.log(100, cleave("40000002", "left"));
  expect(test.tick(600).alerts).toEqual([]);
  const request = test.request();
  expect(request).toMatchObject({ actorIds: ["40000002"], required: ["heading"] });
  expect(
    test.reply(620, request, {
      kind: "positions",
      positions: [{ actorId: "40000002", sampledAtMs: 610, x: 100, y: 100, heading: Math.PI }],
    }).alerts,
  ).toMatchObject([
    { messageKey: "sequence1", dueMs: 620, durationMs: 7280, values: { dir1: "E" } },
  ]);
  expect(test.failures).toEqual([]);
});
it("collects four distinct clones and excludes the two previewed hits from the boss combo", () => {
  const result = run([
    [0, cast("92BC")],
    [1000, null],
    [1100, cast("92BD")],
    [2100, null],
    [2200, position("40000002", 0)],
    [2201, cleave("40000002", "left")],
    [2300, position("40000003", Math.PI / 2)],
    [2301, cleave("40000003", "left")],
    [2801, null],
    [2900, position("40000004", Math.PI)],
    [2901, cleave("40000004", "left")],
    [3000, position("40000005", Math.PI)],
    [3001, cleave("40000005", "right")],
    [3100, position(boss.id, 0)],
    [3200, cast("92BC")],
  ]);
  expect(result.frames[12]?.alerts).toMatchObject([{ messageKey: "twice", values: { dir: "SW" } }]);
  expect(result.session.alerts).toMatchObject([
    { messageKey: "sequence3", values: { dir1: "E", dir2: "W", dir3: "E" } },
  ]);
  expect(result.failures).toEqual([]);
});
it("ignores central Witch Hunt casts and resets its first point between successive waves", () => {
  const result = run([
    [100, witch(100.009, 100.009)],
    [200, witch(95, 95)],
    [300, witch(105, 95)],
    [400, witch(105, 105)],
    [16000, witch(80, 80)],
    [16100, witch(120, 80)],
  ]);
  expect(result.frames[6]?.alerts).toMatchObject([
    { messageKey: "outToIn", values: { dir: "SW" } },
  ]);
  expect(result.frames[7]?.alerts).toEqual([]);
  expect(result.session.alerts).toMatchObject([{ messageKey: "inToOut", values: { dir: "N" } }]);
});
it.each(["00A1", "013C"])("keeps stack marker %s target identities distinct", (id) => {
  expect(run([[100, marker(id)]]).session.alerts).toMatchObject([
    { messageKey: "global.stackOnYou" },
  ]);
  expect(run([[100, marker(id, { id: "10000002", name: "Player" })]]).session.alerts).toMatchObject(
    [{ messageKey: "global.stackOnPlayer" }],
  );
});
it("suppresses spread packets and identifies a targeted tankbuster", () => {
  const result = run([
    [100, marker("0159")],
    [101, marker("0159")],
    [200, marker("01D7")],
  ]);
  expect(result.frames[4]?.alerts).toMatchObject([{ messageKey: "global.spread" }]);
  expect(result.frames[5]?.alerts).toEqual([]);
  expect(result.session.alerts).toMatchObject([{ messageKey: "global.tankBusterOnYou" }]);
});
it.each(["92AC", "92AB"])("matches literal English and Korean boss names for %s", (id) => {
  for (const name of ["Wicked Thunder", "위키드 선더"]) {
    expect(run([[100, combatInput.action(id, { ...boss, name })]]).session.alerts).toHaveLength(1);
  }
});
it("keeps disabled Bewitching Flight guidance inactive and clears pending clone work on wipe", () => {
  const result = run([
    [100, cast("8DE4")],
    [200, cast("8DE6")],
    [300, cleave("40000002", "left")],
    [400, "Director 21:80034E6C:4000000F:4CF:00:00:00"],
    [800, null],
  ]);
  expect(result.alerts).toEqual([]);
});
it("does not reuse a removed clone's heading after its actor ID is recycled", () => {
  const result = run([
    [0, "261 105:Add:40000002:PosX:100:PosY:100:PosZ:0:Heading:3.14159"],
    [100, cleave("40000002", "left")],
    [200, "261 105:Remove:40000002"],
    [300, "261 105:Add:40000002:PosX:100:PosY:100:PosZ:0:Heading:0"],
    [600, null],
  ]).session;
  expect(result.alerts).toEqual([]);
  expect(result.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});
it("drops an incomplete Witch Hunt pair before the next wave", () => {
  const result = run([
    [100, witch(95, 95)],
    [16000, witch(80, 80)],
    [16100, witch(120, 80)],
  ]).session;
  expect(result.alerts).toMatchObject([{ messageKey: "inToOut", values: { dir: "N" } }]);
});
it.each(["92AD", "92B0", "9B4F", "9B55"])("restores pre-second-cleave progress at %s", (id) => {
  const result = run([
    [100, combatInput.action(id, boss)],
    [1000, cast("92BC")],
    [2000, null],
    [2100, position("40000002", Math.PI)],
    [2200, cleave("40000002", "left")],
    [2700, null],
    [2800, position("40000003", Math.PI / 2)],
    [2900, cleave("40000003", "right")],
    [3400, null],
  ]);
  expect(result.frames[9]?.alerts).toEqual([]);
  expect(result.session.alerts).toMatchObject([{ messageKey: "twice", values: { dir: "NE" } }]);
});

it.each(["9B56", "9B57", "92AA"])(
  "restores grouped clones at %s without prior boss cleaves",
  (id) => {
    const result = run([
      [100, combatInput.action(id, boss)],
      [200, combatInput.action("92AD", boss)],
      [300, position("40000002", Math.PI)],
      [400, cleave("40000002", "left")],
      [900, null],
      [1000, position("40000003", Math.PI / 2)],
      [1100, cleave("40000003", "right")],
      [1600, null],
    ]);
    expect(result.frames.slice(0, -1).flatMap((frame) => frame.alerts)).toEqual([]);
    expect(result.session.alerts).toMatchObject([
      { messageKey: "twice", dueMs: 1600, durationMs: 7300, values: { dir: "NE" } },
    ]);
  },
);

it.each(["wipe", "unrelated source"])("does not retain grouped progress after %s", (boundary) => {
  const source = boundary === "wipe" ? boss : { id: "40000009", name: "Other" };
  const events: [number, string | null][] = [[100, combatInput.action("9B56", source)]];
  if (boundary === "wipe") {
    events.push([200, "Director 21:80000000:4000000F:00:00:00:00"]);
    events.push([210, "260 104:1:0:1:1"], [220, "260 104:1:1:1:1"]);
  }
  events.push([300, position("40000002", Math.PI)], [400, cleave("40000002", "left")], [900, null]);
  expect(run(events).session.alerts).toMatchObject([
    { messageKey: "sequence1", dueMs: 900, values: { dir1: "E" } },
  ]);
});

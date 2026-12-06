import { combatInput } from "$project/tests/helpers/combat-input";
import { log, run } from "$src/content/encounters/07-dt/hunts/test-support";
import { content } from "$src/engine/content";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const boss = { id: "4000000A", name: "토크로네" };
const cast = (sequence: number, time: number, ability: string) =>
  log(sequence, time, combatInput.cast(ability, boss));
const topLeft = [52, -826] as const;
const topRight = [54, -826] as const;
const bottomLeft = [52, -824] as const;
const bottomRight = [54, -824] as const;
const castTime = "2026-07-01T12:00:09.000+09:00";

const tempest = (sequence: number, ability: string, pose = "0|0|0|0", targetId = boss.id) =>
  log(
    sequence,
    9000,
    `20|${castTime}|${boss.id}|${boss.name}|${ability}|Tempest|${targetId}||7.00|${pose}|0123456789abcdef0123456789abcdef`,
  );
const tempestExtra = (
  sequence: number,
  time: number,
  source: string,
  id: string,
  timestamp = castTime,
) =>
  log(
    sequence,
    time,
    `263|${timestamp}|${source}|${id}|53|-825|0|${Math.PI / 2}|0123456789abcdef0123456789abcdef`,
  );

function spheres(
  sequence: number,
  time: number,
  first: readonly [number, number],
  second: readonly [number, number],
  count = 7,
) {
  return Array.from({ length: count }, (_item, index) => {
    const actor = (0x40000100 + sequence + index).toString(16);
    const [x, y] = index % 2 === 0 ? first : second;
    return log(sequence + index, time + index, `263 107:${actor}:96F7:${x}:${y}:0:0`);
  });
}

const rotatedOrbWave = () => [
  cast(2, 100, "91DB"),
  ...spheres(3, 200, topLeft, bottomRight),
  ...spheres(10, 1800, topLeft, topRight),
  cast(17, 2000, "91C3"),
];

it.each(["994D", "0994D", "0000994E"])(
  "keeps Ttokrrone as the root actor after sphere cast %s",
  (id) => {
    const sphere = { id: "40000002", name: "모래 구체" };
    const { current } = run("dt-hunt-ttokrrone", [
      cast(2, 100, "91DB"),
      log(3, 200, combatInput.cast(id, sphere)),
    ]);
    expect(current.rootActorId).toBe(boss.id);
    expect(current.encounterReset).toBeUndefined();
  },
);

it.each([
  [topLeft, topRight, "front", "Get Under + Front", "대상 아래로 + 앞"],
  [bottomLeft, bottomRight, "back", "Get Under + Back", "대상 아래로 + 뒤"],
  [topLeft, bottomRight, "back", "Get Under + Left + Back", "대상 아래로 + 왼쪽 + 뒤"],
  [topRight, bottomLeft, "back", "Get Under + Right + Back", "대상 아래로 + 오른쪽 + 뒤"],
] as const)(
  "combines the observed orb wave with Tempest cast timing (%j, %j)",
  async (first, second, end, en, ko) => {
    const { current, registration } = run("dt-hunt-ttokrrone", [
      cast(2, 100, "91DB"),
      ...spheres(3, 200, first, second),
      cast(10, 1000, "91D4"),
    ]);
    const [alert] = current.alerts;
    expect(alert).toMatchObject({ durationMs: 7000, dueMs: 1000, values: { range: "in", end } });
    const i18n = await content.createI18n("en", registration.catalogs);
    const key = alert?.messageKey ?? "";
    const values = alert?.values ?? {};
    expect(content.translate(i18n, key, { language: "en", values }).text).toBe(en);
    expect(content.translate(i18n, key, { language: "ko", values }).text).toBe(ko);
  },
);

it("uses an orb corner for Sandspout and skips the subsequent orb overlay after rotation", () => {
  const { current, frames } = run("dt-hunt-ttokrrone", [
    ...rotatedOrbWave(),
    cast(18, 9000, "91D5"),
    cast(19, 18000, "91DB"),
    cast(20, 19000, "91D5"),
  ]);
  expect(frames[16]?.alerts).toMatchObject([
    {
      messageKey: "sandspoutCorner",
      dueMs: 2000,
      durationMs: 6000,
      values: { end: "back", flank: "left" },
    },
  ]);
  expect(frames[17]?.alerts).toMatchObject([
    { messageKey: "tempestFlank", dueMs: 9000, values: { range: "in", flank: "right" } },
  ]);
  expect(current.alerts).toMatchObject([
    { messageKey: "tempestFlank", dueMs: 19000, values: { range: "in", flank: "right" } },
  ]);
});

it.each([
  ["91D5", "right"],
  ["91D6", "left"],
])("keeps the safe side of %s when joining without any sphere evidence", (id, flank) => {
  const { current } = run("dt-hunt-ttokrrone", [cast(2, 100, id)]);
  expect(current.alerts).toMatchObject([
    { messageKey: "tempestFlank", dueMs: 100, values: { range: "in", flank } },
  ]);
});

it.each([
  [Math.PI, "91D4", "tempestEnd", { range: "in", end: "back" }],
  [0, "91D4", "tempestEnd", { range: "in", end: "front" }],
  [Math.PI / 2, "91D5", "tempestCorner", { range: "in", flank: "right", end: "back" }],
  [-Math.PI / 2, "91D5", "tempestCorner", { range: "out", flank: "left", end: "back" }],
] as const)(
  "rotates the sphere safe area into the observed cast heading %s (%s)",
  (heading, id, key, values) => {
    const { current } = run("dt-hunt-ttokrrone", [
      ...rotatedOrbWave(),
      tempest(18, id, `53|-825|0|${heading}`),
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: key, dueMs: 9000, durationMs: 7000, values },
    ]);
  },
);

it.each(["off-centre", "diagonal"] as const)(
  "keeps the immediate Tempest fallback for an %s cast",
  (pose) => {
    const coordinates = pose === "off-centre" ? "57|-825|0|1.5708" : "53|-825|0|0.7854";
    const { current } = run("dt-hunt-ttokrrone", [
      ...rotatedOrbWave(),
      tempest(18, "91D5", coordinates),
    ]);
    expect(current.alerts).toMatchObject([
      { messageKey: "tempestFlank", dueMs: 9000, values: { range: "in", flank: "right" } },
    ]);
  },
);

it("uses a same-cast extra already received at the Tempest deadline", async () => {
  const { current, frames, registration } = run("dt-hunt-ttokrrone", [
    ...rotatedOrbWave(),
    {
      kind: "log",
      sequence: 18,
      elapsedMs: 8999,
      line: `[12:00:09.000] 263 107:${boss.id.toLowerCase()}:91D5:53:-825:0:1.571`,
    },
    tempest(19, "91D5"),
  ]);
  expect(frames[17]?.alerts).toEqual([]);
  expect(current.alerts).toMatchObject([
    {
      messageKey: "tempestCorner",
      dueMs: 9000,
      values: { range: "in", flank: "right", end: "back" },
    },
  ]);
  const i18n = await content.createI18n("en", registration.catalogs);
  const values = current.alerts[0]?.values ?? {};
  expect(content.translate(i18n, "tempestCorner", { language: "en", values }).text).toBe(
    "Get Under + Right + Back",
  );
  expect(content.translate(i18n, "tempestCorner", { language: "ko", values }).text).toBe(
    "대상 아래로 + 오른쪽 + 뒤",
  );
});

it("uses the observed Tempest heading after joining during the orb wave", () => {
  const { current } = run("dt-hunt-ttokrrone", [
    ...spheres(2, 1800, topLeft, topRight),
    tempest(9, "91D4", `53|-825|0|${Math.PI}`),
  ]);
  expect(current.alerts).toMatchObject([
    { messageKey: "tempestEnd", dueMs: 9000, values: { range: "in", end: "back" } },
  ]);
});

it.each([
  ["actor", "40000002", "91D5", castTime, boss.id],
  ["action", boss.id, "91D6", castTime, boss.id],
  ["timestamp", boss.id, "91D5", "2026-07-01T12:00:08.990+09:00", boss.id],
  ["target", boss.id, "91D5", castTime, "10000001"],
] as const)("ignores the extra on a mismatched Tempest %s", (_field, source, id, time, target) => {
  const { current } = run("dt-hunt-ttokrrone", [
    ...rotatedOrbWave(),
    tempestExtra(18, 8999, source, id, time),
    tempest(19, "91D5", undefined, target),
  ]);
  expect(current.alerts).toMatchObject([
    { messageKey: "tempestFlank", dueMs: 9000, values: { range: "in", flank: "right" } },
  ]);
});

it("does not wait for an extra that arrives after the cast", () => {
  const { current, frames } = run("dt-hunt-ttokrrone", [
    ...rotatedOrbWave(),
    tempest(18, "91D5"),
    tempestExtra(19, 9001, boss.id, "91D5"),
  ]);
  expect(frames[17]?.alerts).toMatchObject([{ messageKey: "tempestFlank", dueMs: 9000 }]);
  expect(current.alerts).toEqual([]);
});

it("keeps the generic Sandspout advice for an incomplete orb wave", () => {
  const { current } = run("dt-hunt-ttokrrone", [
    ...spheres(2, 100, topLeft, bottomRight, 6),
    cast(8, 200, "91C4"),
  ]);
  expect(current.alerts).toMatchObject([
    { messageKey: "sandspout", dueMs: 200, severity: "info", values: { away: "leftFlank" } },
  ]);
});

it("does not use the next orb pattern for an earlier incomplete wave", () => {
  const { current, frames } = run("dt-hunt-ttokrrone", [
    cast(2, 100, "91DB"),
    ...spheres(3, 200, topLeft, bottomRight, 6),
    ...spheres(9, 1800, bottomLeft, bottomRight),
    cast(16, 2500, "91D4"),
    cast(17, 10000, "91D4"),
  ]);
  expect(frames[15]?.alerts).toMatchObject([{ messageKey: "range.in", dueMs: 2500 }]);
  expect(current.alerts).toMatchObject([
    { messageKey: "tempestEnd", dueMs: 10000, values: { range: "in", end: "back" } },
  ]);
});

it.each([
  ["994D", 2100],
  ["994E", 100],
] as const)("keeps the Sandburst deadline for %s", (ability, dueMs) => {
  const sphere = { id: "40000002", name: "모래 구체" };
  const { frames } = run("dt-hunt-ttokrrone", [
    log(2, 100, combatInput.cast(ability, sphere)),
    combatInput.tick(3, 2100),
  ]);
  expect(frames.flatMap(({ alerts }) => alerts)).toMatchObject([
    { messageKey: "avoidSpheres", dueMs, durationMs: 5000, severity: "info" },
  ]);
});

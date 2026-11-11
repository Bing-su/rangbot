import { combatInput } from "$project/tests/helpers/combat-input";
import { tagTeamInputs } from "$project/tests/helpers/r3s";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";
vi.setConfig({ testTimeout: 5000 });
const entry = registry.find(({ id }) => id === "dt-raid-r3s");
if (entry === undefined) {
  throw new Error("Missing R3S");
}
const { encounter } = entry;
const boss = { id: "40000001", name: "Brute Bomber" };
const player = { id: "10000001", name: "Player" };
const opening = [
  combatInput.zone(1, 0, "4CE"),
  combatInput.log(2, 0, "ChangePrimaryPlayer 02:10000001:Player"),
];
it.each([
  ["93D8", "outSpread"],
  ["93D9", "inSpread"],
  ["93DE", "awaySpread"],
  ["93DF", "knockbackSpread"],
  ["93DA", "outPartners"],
  ["93DB", "inPartners"],
  ["93E0", "awayPartners"],
  ["93E1", "knockbackPartners"],
  ["9425", "global.aoe"],
  ["93FE", "global.getBehind"],
  ["9752", "specialSpread"],
  ["940A", "specialPartners"],
])("preserves the info warning for %s in both log languages", (id, messageKey) => {
  for (const name of ["Brute Bomber", "브루트 봄버"]) {
    const result = replay.run(encounter, [
      ...opening,
      combatInput.log(3, 100, combatInput.cast(id, { ...boss, name })),
    ]).current;
    expect(result.alerts).toMatchObject([{ messageKey, severity: "info" }]);
    expect(result.contentFailures).toEqual([]);
  }
});
it.each([
  ["first", 9000],
  ["two", 12000],
  ["all", 15000],
] as const)("warns for %s towers at the configured deadline", (option, delay) => {
  const result = replay.run(
    encounter,
    [
      ...opening,
      combatInput.log(3, 100, combatInput.cast("93FB", boss)),
      combatInput.tick(4, delay + 99),
      combatInput.tick(5, delay + 100),
    ],
    { logLanguage: "unknown", options: { "dt-raid-r3s.barbarousBarrageKnockback": option } },
  );
  expect(result.frames[3]?.alerts).toEqual([]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "global.knockback", severity: "info" },
  ]);
});
it("keeps the default knockback option silent", () => {
  const result = replay.run(encounter, [
    ...opening,
    combatInput.log(3, 100, combatInput.cast("93FB", boss)),
    combatInput.tick(4, 20000),
  ]);
  expect(result.frames.flatMap((frame) => frame.alerts)).toEqual([]);
});
it.each([
  ["FB8", 40, "shortFuse", "info"],
  ["FB9", 10, "longFuse", "info"],
  ["FB4", 29.99, "shortFuse", "alert"],
  ["FB4", 30, "longFuse", "alert"],
] as const)("handles %s at %s seconds only on self", (id, duration, key, severity) => {
  const result = replay.run(encounter, [
    ...opening,
    combatInput.log(3, 100, combatInput.gain(id, boss, player, "00", duration)),
    combatInput.log(
      4,
      200,
      combatInput.gain(id, boss, { id: "10000002", name: "Player" }, "00", duration),
    ),
  ]);
  expect(result.frames[2]?.alerts).toMatchObject([{ messageKey: key, severity }]);
  expect(result.current.alerts).toEqual([]);
});
it.each([
  ["9752", "global.spread"],
  ["940A", "partners"],
])("delivers %s reminder after 20 seconds and cancels on wipe", (id, key) => {
  const inputs = [...opening, combatInput.log(3, 100, combatInput.cast(id, boss))];
  expect(
    replay.run(encounter, [...inputs, combatInput.tick(4, 20100)]).current.alerts,
  ).toMatchObject([{ messageKey: key, durationMs: 7000 }]);
  expect(
    replay.run(encounter, [
      ...inputs,
      combatInput.log(4, 200, "Director 21:80034E6C:4000000F:4CE:00:00:00"),
      combatInput.tick(5, 20100),
    ]).current.alerts,
  ).toEqual([]);
});
it("warns for a shared tankbuster on self", () => {
  expect(
    replay.run(encounter, [
      ...opening,
      combatInput.log(3, 100, combatInput.cast("9423", boss, player)),
    ]).current.alerts,
  ).toMatchObject([{ messageKey: "global.sharedTankBusterOnYou" }]);
});
it("does not fabricate tower directions from absent cast coordinates", () => {
  const cast = "StartsCasting 14:40000001:Brute Bomber:9AE8:Action:E0000000::10.0::::";
  const result = replay.run(encounter, [...opening, combatInput.log(3, 100, cast)]).current;
  expect(result.alerts).toEqual([]);
  expect(result.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});
it.each([
  [false, false],
  [true, false],
  [true, true],
])("resolves Tag Team second=%s mistFirst=%s without a phase counter", (second, mistFirst) => {
  const inputs = tagTeamInputs(second, mistFirst);
  const result = replay.run(encounter, [
    combatInput.zone(1, 0, "4CE"),
    ...inputs,
    combatInput.tick(20, 300),
  ]);
  const alerts = result.frames.flatMap((frame) => frame.alerts);
  expect(alerts.find((alert) => alert.messageKey === "tethered")).toMatchObject({
    values: { dir: "N" },
  });
  expect(alerts.filter((alert) => alert.messageKey.startsWith("safe"))).toMatchObject([
    {
      messageKey: second ? "safeOne" : "safeTwo",
      durationMs: second ? 12700 : 10700,
      values: second ? { first: "NW", last: "SW" } : { first: "N", second: "NW", last: "SW" },
    },
  ]);
  expect(result.frames.flatMap((frame) => frame.contentFailures)).toEqual([]);
});
it("clears old clone evidence at the next Tag Team and ignores duplicate clone casts", () => {
  const inputs = tagTeamInputs();
  const last = inputs.at(-1);
  if (last === undefined) {
    throw new Error("Missing clone cast");
  }
  const result = replay.run(encounter, [
    combatInput.zone(1, 0, "4CE"),
    ...inputs,
    combatInput.log(20, 200, last.line),
    combatInput.log(21, 300, combatInput.cast("93E7", boss)),
    combatInput.log(22, 400, "263 107:40000001:9BD7:100:100:0:0"),
    combatInput.tick(23, 500),
  ]);
  expect(
    result.frames
      .flatMap((frame) => frame.alerts)
      .filter((alert) => alert.messageKey.startsWith("safe")),
  ).toHaveLength(1);
  expect(result.current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});
it.each(["positions", "unavailable"] as const)("handles tether position query %s", (kind) => {
  let frame = replay.run(encounter, [
    ...opening,
    combatInput.log(
      3,
      100,
      "Tether 23:40000002:Brute Distortion:10000001:Player:0000:0000:0112:0000:0000:0000",
    ),
  ]).current;
  const request = frame.positionRequests[0];
  if (request === undefined) {
    throw new Error("Missing tether position query");
  }
  frame = session.step(frame, {
    kind: "positionQueryResult",
    sequence: 4,
    elapsedMs: 200,
    requestId: request.requestId,
    result:
      kind === "positions"
        ? { kind, positions: [{ actorId: "40000002", sampledAtMs: 200, x: 100, y: 80 }] }
        : { kind },
  });
  expect(frame.alerts).toMatchObject(
    kind === "positions" ? [{ messageKey: "tethered", values: { dir: "N" } }] : [],
  );
  expect(frame.ruleTrace.some((trace) => trace.reason === "insufficientEvidence")).toBe(
    kind === "unavailable",
  );
});
it("cancels a pending tether query when the next Tag Team begins", () => {
  let frame = replay.run(encounter, [
    ...opening,
    combatInput.log(
      3,
      100,
      "Tether 23:40000002:Brute Distortion:10000001:Player:0000:0000:0112:0000:0000:0000",
    ),
  ]).current;
  const request = frame.positionRequests[0];
  if (request === undefined) {
    throw new Error("Missing tether position query");
  }
  frame = session.step(frame, combatInput.log(4, 200, combatInput.cast("93E7", boss)));
  frame = session.step(frame, {
    kind: "positionQueryResult",
    sequence: 5,
    elapsedMs: 300,
    requestId: request.requestId,
    result: {
      kind: "positions",
      positions: [{ actorId: "40000002", sampledAtMs: 300, x: 100, y: 80 }],
    },
  });
  expect(frame.alerts).toEqual([]);
});
it("does not reuse a first Tag Team result after a wipe", () => {
  const inputs = tagTeamInputs();
  const result = replay.run(encounter, [
    combatInput.zone(1, 0, "4CE"),
    ...inputs,
    combatInput.log(20, 300, "Director 21:80034E6C:4000000F:4CE:00:00:00"),
    combatInput.log(21, 400, "263 107:40000001:9BD7:100:100:0:0"),
    combatInput.tick(22, 500),
  ]);
  expect(result.current.alerts).toEqual([]);
  expect(result.current.ruleTrace).toMatchObject([{ reason: "insufficientEvidence" }]);
});

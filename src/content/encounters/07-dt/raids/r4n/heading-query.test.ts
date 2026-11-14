import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
import {
  r4nBoss as boss,
  r4nCleave as cleave,
  r4nPosition as position,
  r4nOpeningInputs,
} from "$project/tests/helpers/r4n";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";
vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4n");
if (registration === undefined) {
  throw new Error("Missing R4N");
}
const { encounter } = registration;
const createRun = (events: readonly (readonly [number, string | null])[]) =>
  runEncounter(encounter, r4nOpeningInputs(events));
function pending() {
  return createRun([
    [100, cleave("40000002", "left")],
    [600, null],
  ]);
}
function headingResult(heading?: number, sampledAtMs = 700) {
  return {
    kind: "positions" as const,
    positions: [
      {
        actorId: "40000002",
        x: 100,
        y: 100,
        sampledAtMs,
        ...(heading === undefined ? {} : { heading }),
      },
    ],
  };
}
it.each([
  [0, "W"],
  [Math.PI, "E"],
  [-Math.PI / 2, "N"],
] as const)("recovers missing heading %s and keeps the original expiry", (heading, direction) => {
  const run = pending();
  expect(run.session.positionRequests).toMatchObject([
    { actorIds: ["40000002"], maxAgeMs: 1000, timeoutMs: 1000 },
  ]);
  const resolved = run.reply(700, run.request(), headingResult(heading));
  expect(resolved.alerts).toMatchObject([
    { messageKey: "sequence1", durationMs: 7200, values: { dir1: direction } },
  ]);
});
it("uses an observed fresh heading without querying", () => {
  const run = createRun([
    [100, cleave("40000002", "left")],
    [200, position("40000002", Math.PI)],
    [600, null],
  ]);
  expect(run.session.positionRequests).toEqual([]);
  expect(run.session.alerts).toMatchObject([{ values: { dir1: "E" }, durationMs: 7300 }]);
});
it("queries when the last observed heading is stale", () => {
  const run = createRun([
    [0, position("40000002", Math.PI)],
    [31000, cleave("40000002", "left")],
    [31500, null],
  ]);
  expect(run.session.positionRequests).toMatchObject([{ actorIds: ["40000002"] }]);
});
it.each([true, false])(
  "uses newer observed evidence when the query includes heading=%s",
  (includeHeading) => {
    const run = pending();
    const request = run.request();
    run.log(650, position("40000002", Math.PI));
    run.reply(700, request, headingResult(includeHeading ? 0 : undefined, 600));
    expect(run.session.alerts).toMatchObject([{ values: { dir1: "E" } }]);
  },
);
it("does not manufacture a direction from a position-only reply", () => {
  const run = pending();
  const resolved = run.reply(700, run.request(), headingResult());
  expect(resolved.alerts).toEqual([]);
  expect(resolved.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it.each(["stale", "future", "unavailable", "timeout"] as const)(
  "does not use a %s heading reply",
  (kind) => {
    const run = createRun([
      [2000, cleave("40000002", "left")],
      [2500, null],
    ]);
    let resolved;
    if (kind === "timeout") {
      resolved = run.tick(3501);
    } else if (kind === "unavailable") {
      resolved = run.reply(2600, run.request(), { kind: "unavailable" });
    } else {
      resolved = run.reply(2600, run.request(), headingResult(0, kind === "stale" ? 0 : 3000));
    }
    expect(resolved.alerts).toEqual([]);
    expect(resolved.ruleTrace).toEqual(
      expect.arrayContaining([
        expect.objectContaining({
          reason: kind === "stale" || kind === "future" ? "stale" : "insufficientEvidence",
        }),
      ]),
    );
  },
);
it("rejects a query result for an actor ID recycled while waiting", () => {
  const run = createRun([
    [0, "261 105:Add:40000002:Name:Clone"],
    [100, cleave("40000002", "left")],
    [600, null],
  ]);
  const request = run.request();
  run.log(620, "261 105:Remove:40000002");
  run.log(630, "261 105:Add:40000002:Name:Other");
  run.reply(700, request, headingResult(0));
  expect(run.session.alerts).toEqual([]);
});

it("rejects a late heading for a removed clone without an observed spawn", () => {
  const run = pending();
  const request = run.request();
  run.log(650, "261 105:Remove:40000002");
  expect(run.reply(700, request, headingResult(0)).alerts).toEqual([]);
});
it.each(["wipe", "sourceLost"])("cancels a pending heading query on %s", (kind) => {
  const run = pending();
  const request = run.request();
  if (kind === "wipe") {
    run.log(650, "Director 21:80034E6C:4000000F:4CF:00:00:00");
  } else {
    run.next({ kind, elapsedMs: 650 });
  }
  run.reply(700, request, headingResult(0));
  expect(run.session.alerts).toEqual([]);
});
it("keeps a pending preview separate from later clones and queries only missing combo headings", () => {
  const run = createRun([
    [100, combatInput.action("92AD", boss)],
    [1000, combatInput.cast("92BC", boss)],
    [2000, null],
    [2100, cleave("40000002", "left")],
    [2200, cleave("40000003", "right")],
    [2700, null],
  ]);
  const preview = run.request();
  expect(run.session.positionRequests).toMatchObject([{ actorIds: ["40000002", "40000003"] }]);
  run.log(2800, cleave("40000004", "left"));
  run.reply(2900, preview, {
    kind: "positions",
    positions: [
      { actorId: "40000002", sampledAtMs: 2900, x: 100, y: 100, heading: Math.PI },
      { actorId: "40000003", sampledAtMs: 2900, x: 100, y: 100, heading: Math.PI / 2 },
    ],
  });
  expect(run.session.alerts).toMatchObject([{ messageKey: "twice", values: { dir: "NE" } }]);
  run.log(3000, cleave("40000005", "right"));
  run.log(3100, position(boss.id, 0));
  const combo = run.request(run.log(3200, combatInput.cast("92BC", boss)));
  expect(run.session.positionRequests).toMatchObject([{ actorIds: ["40000004", "40000005"] }]);
  run.reply(3300, combo, {
    kind: "positions",
    positions: [
      { actorId: "40000004", sampledAtMs: 3300, x: 100, y: 100, heading: Math.PI },
      { actorId: "40000005", sampledAtMs: 3300, x: 100, y: 100, heading: Math.PI },
    ],
  });
  expect(run.session.alerts).toMatchObject([
    { messageKey: "sequence3", durationMs: 7200, values: { dir1: "E", dir2: "W", dir3: "E" } },
  ]);
});
it("cancels a late preview when the boss combo takes ownership", () => {
  const run = pending();
  const request = run.request();
  run.log(650, combatInput.cast("92BC", { ...boss, name: "위키드 선더" }));
  const resolved = run.reply(700, request, headingResult(0));
  expect(resolved.alerts).toEqual([]);
});
it("keeps the preview when an unrelated actor casts the combo ID", () => {
  const run = pending();
  const request = run.request();
  run.log(650, combatInput.cast("92BC", { id: "40000003", name: "Other" }));
  expect(run.reply(700, request, headingResult(0)).alerts).toMatchObject([
    { messageKey: "sequence1", durationMs: 7200, values: { dir1: "W" } },
  ]);
});
it("uses an updated cleave side for the same collected actor while the query is pending", () => {
  const run = pending();
  const request = run.request();
  run.log(650, cleave("40000002", "right"));
  run.reply(700, request, headingResult(0));
  expect(run.session.alerts).toMatchObject([{ messageKey: "sequence1", values: { dir1: "E" } }]);
});
it("rejects a boss combo reply if the boss actor is replaced during the query", () => {
  const run = createRun([
    [100, cleave("40000002", "left")],
    [150, combatInput.cast("92BC", boss)],
  ]);
  const request = run.request();
  run.log(200, `261 105:Add:${boss.id}:Name:Replacement`);
  run.reply(300, request, {
    kind: "positions",
    positions: [
      { actorId: "40000002", sampledAtMs: 300, x: 100, y: 100, heading: 0 },
      { actorId: boss.id, sampledAtMs: 300, x: 100, y: 100, heading: Math.PI },
    ],
  });
  expect(run.session.alerts).toEqual([]);
});

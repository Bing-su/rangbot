import { combatInput } from "$project/tests/helpers/combat-input";
import {
  r4nBoss as boss,
  r4nCleave as cleave,
  r4nPosition as position,
  r4nInputs,
} from "$project/tests/helpers/r4n";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";
vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4n");
if (registration === undefined) {
  throw new Error("Missing R4N");
}
const { encounter } = registration;
const run = (events: readonly (readonly [number, string | null])[]) =>
  replay.run(encounter, r4nInputs(events)).current;
function pending() {
  return run([
    [100, cleave("40000002", "left")],
    [600, null],
  ]);
}
function requestId(frame: ReturnType<typeof session.create>) {
  const request = frame.positionRequests[0];
  if (request === undefined) {
    throw new Error("Missing heading query");
  }
  return request.requestId;
}
function reply(id: string, heading?: number, sampledAtMs = 700) {
  return {
    kind: "positionQueryResult",
    sequence: 20,
    elapsedMs: 700,
    requestId: id,
    result: {
      kind: "positions",
      positions: [
        {
          actorId: "40000002",
          x: 100,
          y: 100,
          sampledAtMs,
          ...(heading === undefined ? {} : { heading }),
        },
      ],
    },
  };
}
it.each([
  [0, "W"],
  [Math.PI, "E"],
  [-Math.PI / 2, "N"],
] as const)("recovers missing heading %s and keeps the original expiry", (heading, direction) => {
  const frame = pending();
  expect(frame.positionRequests).toMatchObject([
    { actorIds: ["40000002"], maxAgeMs: 1000, timeoutMs: 1000 },
  ]);
  const resolved = session.step(frame, reply(requestId(frame), heading));
  expect(resolved.alerts).toMatchObject([
    { messageKey: "sequence1", durationMs: 7200, values: { dir1: direction } },
  ]);
});
it("uses an observed fresh heading without querying", () => {
  const frame = run([
    [100, cleave("40000002", "left")],
    [200, position("40000002", Math.PI)],
    [600, null],
  ]);
  expect(frame.positionRequests).toEqual([]);
  expect(frame.alerts).toMatchObject([{ values: { dir1: "E" }, durationMs: 7300 }]);
});
it("queries when the last observed heading is stale", () => {
  const frame = run([
    [0, position("40000002", Math.PI)],
    [31000, cleave("40000002", "left")],
    [31500, null],
  ]);
  expect(frame.positionRequests).toMatchObject([{ actorIds: ["40000002"] }]);
});
it.each([true, false])(
  "uses newer observed evidence when the query includes heading=%s",
  (includeHeading) => {
    let frame = pending();
    const id = requestId(frame);
    frame = session.step(frame, combatInput.log(10, 650, position("40000002", Math.PI)));
    const input = reply(id, 0, 600);
    if (!includeHeading) {
      delete input.result.positions[0]?.heading;
    }
    frame = session.step(frame, input);
    expect(frame.alerts).toMatchObject([{ values: { dir1: "E" } }]);
  },
);
it("does not manufacture a direction from a position-only reply", () => {
  const frame = pending();
  const input = reply(requestId(frame));
  delete input.result.positions[0]?.heading;
  const resolved = session.step(frame, input);
  expect(resolved.alerts).toEqual([]);
  expect(resolved.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it.each(["stale", "future", "unavailable", "timeout"] as const)(
  "does not use a %s heading reply",
  (kind) => {
    const frame = run([
      [2000, cleave("40000002", "left")],
      [2500, null],
    ]);
    const input = { ...reply(requestId(frame), 0, kind === "stale" ? 0 : 3000), elapsedMs: 2600 };
    let resolved;
    if (kind === "timeout") {
      resolved = session.step(frame, combatInput.tick(20, 3501));
    } else if (kind === "unavailable") {
      resolved = session.step(frame, { ...input, result: { kind: "unavailable" } });
    } else {
      resolved = session.step(frame, input);
    }
    expect(resolved.alerts).toEqual([]);
    expect(resolved.ruleTrace).toEqual(
      expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
    );
  },
);
it("rejects a query result for an actor ID recycled while waiting", () => {
  let frame = run([
    [0, "261 105:Add:40000002:Name:Clone"],
    [100, cleave("40000002", "left")],
    [600, null],
  ]);
  const id = requestId(frame);
  frame = session.step(frame, combatInput.log(10, 620, "261 105:Remove:40000002"));
  frame = session.step(frame, combatInput.log(11, 630, "261 105:Add:40000002:Name:Other"));
  frame = session.step(frame, reply(id, 0));
  expect(frame.alerts).toEqual([]);
});
it.each(["wipe", "sourceLost"])("cancels a pending heading query on %s", (kind) => {
  let frame = pending();
  const id = requestId(frame);
  frame = session.step(
    frame,
    kind === "wipe"
      ? combatInput.log(10, 650, "Director 21:80034E6C:4000000F:4CF:00:00:00")
      : { kind, sequence: 10, elapsedMs: 650 },
  );
  frame = session.step(frame, reply(id, 0));
  expect(frame.alerts).toEqual([]);
});
it("keeps a pending preview separate from later clones and queries only missing combo headings", () => {
  let frame = run([
    [100, combatInput.action("92AD", boss)],
    [1000, combatInput.cast("92BC", boss)],
    [2000, null],
    [2100, cleave("40000002", "left")],
    [2200, cleave("40000003", "right")],
    [2700, null],
  ]);
  const previewId = requestId(frame);
  expect(frame.positionRequests).toMatchObject([{ actorIds: ["40000002", "40000003"] }]);
  frame = session.step(frame, combatInput.log(10, 2800, cleave("40000004", "left")));
  frame = session.step(frame, {
    kind: "positionQueryResult",
    sequence: 11,
    elapsedMs: 2900,
    requestId: previewId,
    result: {
      kind: "positions",
      positions: [
        { actorId: "40000002", sampledAtMs: 2900, x: 100, y: 100, heading: Math.PI },
        { actorId: "40000003", sampledAtMs: 2900, x: 100, y: 100, heading: Math.PI / 2 },
      ],
    },
  });
  expect(frame.alerts).toMatchObject([{ messageKey: "twice", values: { dir: "NE" } }]);
  frame = session.step(frame, combatInput.log(12, 3000, cleave("40000005", "right")));
  frame = session.step(frame, combatInput.log(13, 3100, position(boss.id, 0)));
  frame = session.step(frame, combatInput.log(14, 3200, combatInput.cast("92BC", boss)));
  const comboId = requestId(frame);
  expect(frame.positionRequests).toMatchObject([{ actorIds: ["40000004", "40000005"] }]);
  frame = session.step(frame, {
    kind: "positionQueryResult",
    sequence: 15,
    elapsedMs: 3300,
    requestId: comboId,
    result: {
      kind: "positions",
      positions: [
        { actorId: "40000004", sampledAtMs: 3300, x: 100, y: 100, heading: Math.PI },
        { actorId: "40000005", sampledAtMs: 3300, x: 100, y: 100, heading: Math.PI },
      ],
    },
  });
  expect(frame.alerts).toMatchObject([
    { messageKey: "sequence3", durationMs: 7200, values: { dir1: "E", dir2: "W", dir3: "E" } },
  ]);
});
it("cancels a late preview when the boss combo takes ownership", () => {
  let frame = pending();
  const id = requestId(frame);
  frame = session.step(
    frame,
    combatInput.log(10, 650, combatInput.cast("92BC", { ...boss, name: "위키드 선더" })),
  );
  const resolved = session.step(frame, reply(id, 0));
  expect(resolved.alerts).toEqual([]);
});
it("uses an updated cleave side for the same collected actor while the query is pending", () => {
  let frame = pending();
  const id = requestId(frame);
  frame = session.step(frame, combatInput.log(10, 650, cleave("40000002", "right")));
  frame = session.step(frame, reply(id, 0));
  expect(frame.alerts).toMatchObject([{ messageKey: "sequence1", values: { dir1: "E" } }]);
});
it("rejects a boss combo reply if the boss actor is replaced during the query", () => {
  let frame = run([
    [100, cleave("40000002", "left")],
    [150, combatInput.cast("92BC", boss)],
  ]);
  const id = requestId(frame);
  frame = session.step(frame, combatInput.log(10, 200, `261 105:Add:${boss.id}:Name:Replacement`));
  frame = session.step(frame, {
    kind: "positionQueryResult",
    sequence: 11,
    elapsedMs: 300,
    requestId: id,
    result: {
      kind: "positions",
      positions: [
        { actorId: "40000002", sampledAtMs: 300, x: 100, y: 100, heading: 0 },
        { actorId: boss.id, sampledAtMs: 300, x: 100, y: 100, heading: Math.PI },
      ],
    },
  });
  expect(frame.alerts).toEqual([]);
});

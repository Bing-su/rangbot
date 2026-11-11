import { combatInput } from "$project/tests/helpers/combat-input";
import {
  r4sBoss as boss,
  r4sPlayer as player,
  r4sControl,
  r4sHit,
  r4sInputs,
  r4sPosition,
  r4sTwilightEvents,
} from "$project/tests/helpers/r4s";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const run = (events: readonly (readonly [number, string | null])[]) =>
  replay.run(registration.encounter, r4sInputs(events));
const cast = (id: string) => combatInput.cast(id, boss);
function reply(frame: ReturnType<typeof session.create>, sampledAtMs = 500) {
  const request = frame.positionRequests[0];
  if (request === undefined) {
    throw new Error("Missing replica query");
  }
  return {
    kind: "positionQueryResult",
    sequence: 100,
    elapsedMs: 500,
    requestId: request.requestId,
    result: {
      kind: "positions",
      positions: [
        { actorId: "40000010", x: 100, y: 145, sampledAtMs },
        { actorId: "40000011", x: 120, y: 165, sampledAtMs },
        { actorId: "40000012", x: 100, y: 185, sampledAtMs },
        { actorId: "40000013", x: 80, y: 165, sampledAtMs },
      ],
    },
  };
}
it("combines both Twilight waves and consumes the second safe spot at Wicked Special", () => {
  const first = run(r4sTwilightEvents()).current;
  expect(first.positionRequests).toEqual([]);
  expect(first.alerts).toMatchObject([
    { messageKey: "twilightSequence", durationMs: 9000, values: { first: "NW", second: "SE" } },
  ]);
  const combo = session.step(first, combatInput.log(100, 1000, cast("9610")));
  expect(combo.alerts).toMatchObject([
    { messageKey: "twilightSpecial", values: { dir: "SE", safe: "Sides" } },
  ]);
  expect(session.step(combo, combatInput.log(101, 2000, cast("9612"))).alerts).toMatchObject([
    { messageKey: "specialMiddle" },
  ]);
});
it("ignores duplicate replica signals instead of advancing the four-clone collector", () => {
  const events = r4sTwilightEvents();
  events.splice(6, 0, [301, r4sControl("40000010", "11D8")]);
  expect(run(events).current.alerts).toMatchObject([{ messageKey: "twilightSequence" }]);
});
it("queries all missing replicas together and retains the original expiry", () => {
  const frame = run(r4sTwilightEvents(false)).current;
  expect(frame.positionRequests).toMatchObject([
    { actorIds: ["40000010", "40000011", "40000012", "40000013"] },
  ]);
  expect(session.step(frame, reply(frame)).alerts).toMatchObject([
    { messageKey: "twilightSequence", durationMs: 8930, values: { first: "NW" } },
  ]);
});
it.each(["special", "phase", "wipe", "sourceLost"] as const)(
  "discards a pending Twilight query after %s",
  (reason) => {
    const frame = run(r4sTwilightEvents(false)).current;
    const input = reply(frame);
    let cancelled;
    if (reason === "sourceLost") {
      cancelled = session.step(frame, { kind: "sourceLost", sequence: 50, elapsedMs: 450 });
    } else {
      const lines = {
        special: cast("9610"),
        phase: cast("9AB9"),
        wipe: "Director 21:80034E6C:4000000F:4D0:00:00:00",
      };
      const line = lines[reason];
      cancelled = session.step(frame, combatInput.log(50, 450, line));
    }
    expect(session.step(cancelled, input).alerts).toEqual([]);
  },
);
it("does not use a recycled replica's query coordinates", () => {
  const frame = run(r4sTwilightEvents(false)).current;
  const input = reply(frame);
  const removed = session.step(frame, combatInput.log(50, 450, "261 105:Remove:40000010"));
  const replaced = session.step(removed, combatInput.log(51, 460, "261 105:Add:40000010"));
  const resolved = session.step(replaced, input);
  expect(resolved.alerts).toMatchObject([{ messageKey: "twilightBait" }]);
  expect(resolved.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it("falls back to puddle baiting when replica positions time out", () => {
  const frame = run(r4sTwilightEvents(false)).current;
  expect(session.step(frame, combatInput.tick(100, 1431)).alerts).toMatchObject([
    { messageKey: "twilightBait", durationMs: 8000 },
  ]);
});
it.each(["11D1", "11D3"])("combines Midnight %s with both partner/spread orders", (param) => {
  for (const ability of ["962B", "962C"]) {
    const result = run([
      [100, cast("9AB9")],
      [200, r4sPosition("40000010", 100, 145)],
      [300, r4sControl("40000010", param)],
      [310, r4sControl("40000011", "11D4")],
      [810, null],
      [1000, cast(ability)],
      [1200, null],
      [2000, r4sHit(ability, player)],
    ]);
    expect(result.frames.at(-2)?.alerts).toMatchObject([
      {
        messageKey: "midnightCombo",
        values: {
          safe: param === "11D3" ? "Cardinals" : "Intercards",
          adds: param === "11D3" ? "wings" : "gun",
          mech: ability === "962B" ? "partners" : "spread",
        },
      },
    ]);
    expect(result.current.alerts).toMatchObject([
      {
        values: {
          safe: "Intercards",
          adds: "wings",
          mech: ability === "962B" ? "spread" : "partners",
        },
      },
    ]);
  }
});
it("keeps partner/spread instructions when Midnight position evidence is absent", () => {
  expect(
    run([
      [100, cast("9AB9")],
      [200, cast("962B")],
      [400, null],
    ]).current.alerts,
  ).toMatchObject([{ messageKey: "starMechanicpartners" }]);
});
it("reads a replica position arriving during the collection delay", () => {
  const result = run([
    [100, cast("9AB9")],
    [200, r4sControl("40000010", "11D1")],
    [300, r4sPosition("40000010", 120, 145)],
    [700, null],
    [1000, cast("962B")],
    [1200, null],
  ]);
  expect(result.current.alerts).toMatchObject([
    { messageKey: "midnightCombo", values: { safe: "Cardinals" } },
  ]);
});

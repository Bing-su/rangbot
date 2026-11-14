import { combatInput } from "$project/tests/helpers/combat-input";
import { runEncounter } from "$project/tests/helpers/encounter-driver";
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
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const registration = registry.find(({ id }) => id === "dt-raid-r4s");
if (registration === undefined) {
  throw new Error("Missing R4S");
}
const run = (events: readonly (readonly [number, string | null])[]) =>
  runEncounter(registration.encounter, r4sInputs(events));
const cast = (id: string) => combatInput.cast(id, boss);
const replicaPositions = {
  kind: "positions" as const,
  positions: [
    { actorId: "40000010", x: 100, y: 145, sampledAtMs: 500 },
    { actorId: "40000011", x: 120, y: 165, sampledAtMs: 500 },
    { actorId: "40000012", x: 100, y: 185, sampledAtMs: 500 },
    { actorId: "40000013", x: 80, y: 165, sampledAtMs: 500 },
  ],
};
it.each([combatInput.cast, combatInput.action])(
  "combines both Twilight waves after phase signal %#",
  (signal) => {
    const events = r4sTwilightEvents();
    events[0] = [100, signal("9623", boss)];
    const result = run(events);
    const first = result.session;
    expect(first.positionRequests).toEqual([]);
    expect(first.alerts).toMatchObject([
      { messageKey: "twilightSequence", durationMs: 9000, values: { first: "NW", second: "SE" } },
    ]);
    const combo = result.log(1000, cast("9610"));
    expect(combo.alerts).toMatchObject([
      { messageKey: "twilightSpecial", values: { dir: "SE", safe: "Sides" } },
    ]);
    expect(result.log(2000, cast("9612")).alerts).toMatchObject([{ messageKey: "specialMiddle" }]);
  },
);
it("ignores duplicate replica signals instead of advancing the four-clone collector", () => {
  const events = r4sTwilightEvents();
  events.splice(6, 0, [301, r4sControl("40000010", "11D8")]);
  expect(run(events).session.alerts).toMatchObject([{ messageKey: "twilightSequence" }]);
});
it("queries all missing replicas together and retains the original expiry", () => {
  const result = run(r4sTwilightEvents(false));
  expect(result.session.positionRequests).toMatchObject([
    { actorIds: ["40000010", "40000011", "40000012", "40000013"] },
  ]);
  expect(result.reply(500, result.request(), replicaPositions).alerts).toMatchObject([
    { messageKey: "twilightSequence", durationMs: 8930, values: { first: "NW" } },
  ]);
});
it.each(["special", "phase", "phaseAction", "wipe", "sourceLost"] as const)(
  "discards a pending Twilight query after %s",
  (reason) => {
    const result = run(r4sTwilightEvents(false));
    const request = result.request();
    if (reason === "sourceLost") {
      result.next({ kind: "sourceLost", elapsedMs: 450 });
    } else {
      const lines = {
        special: cast("9610"),
        phase: cast("9AB9"),
        phaseAction: r4sHit("9AB9", boss),
        wipe: "Director 21:80034E6C:4000000F:4D0:00:00:00",
      };
      const line = lines[reason];
      result.log(450, line);
    }
    expect(result.reply(500, request, replicaPositions).alerts).toEqual([]);
  },
);
it("does not use a recycled replica's query coordinates", () => {
  const result = run(r4sTwilightEvents(false));
  const request = result.request();
  result.log(450, "261 105:Remove:40000010");
  result.log(460, "261 105:Add:40000010");
  const resolved = result.reply(500, request, replicaPositions);
  expect(resolved.alerts).toMatchObject([{ messageKey: "twilightBait" }]);
  expect(resolved.ruleTrace).toEqual(
    expect.arrayContaining([expect.objectContaining({ reason: "insufficientEvidence" })]),
  );
});
it("keeps pending Twilight guidance when another actor casts the Special ID", () => {
  const result = run(r4sTwilightEvents(false));
  const request = result.request();
  result.log(450, combatInput.cast("9610", { id: "40000020", name: "Other" }));
  expect(result.reply(500, request, replicaPositions).alerts).toMatchObject([
    { messageKey: "twilightSequence", durationMs: 8930, values: { first: "NW" } },
  ]);
});
it("falls back to puddle baiting when replica positions time out", () => {
  const result = run(r4sTwilightEvents(false));
  expect(result.tick(1431).alerts).toMatchObject([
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
    expect(result.session.alerts).toMatchObject([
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
    ]).session.alerts,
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
  expect(result.session.alerts).toMatchObject([
    { messageKey: "midnightCombo", values: { safe: "Cardinals" } },
  ]);
});

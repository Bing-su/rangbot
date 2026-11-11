import recordings from "$project/tests/fixtures/r4s-sword-tethers.json";
import { combatInput } from "$project/tests/helpers/combat-input";
import {
  r4sBoss,
  r4sSwordPositions,
  r4sSwordTether,
  r4sSwordTethers,
  r4sSwordTower,
} from "$project/tests/helpers/r4s";
import { swordScenario } from "$project/tests/helpers/r4s-swords";
import { session } from "$src/engine/session/session";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });
const { start, reply, advance } = swordScenario;
it.each([
  [90, "left", "1 => 2 => 3 => 4"],
  [110, "right", "4 => 3 => 2 => 1"],
] as const)("discovers swords and calls the %s route", (x, side, order) => {
  const frame = start();
  expect(frame.positionRequests).toMatchObject([{ bnpcId: 17327 }]);
  const discovered = session.step(frame, reply(frame));
  expect(advance(discovered, x, r4sSwordTethers(1)).current.alerts).toMatchObject([
    {
      messageKey: "swordsStart",
      severity: "alert",
      durationMs: 8000,
      values: { side, first: Number(order[0]) },
    },
  ]);
  expect(advance(discovered, x, r4sSwordTethers(3)).current.alerts).toMatchObject([
    { messageKey: "swordsRoute", severity: "info", durationMs: 24000, values: { side, order } },
  ]);
});
it("retains all tethers while discovery is pending without extending the route expiry", () => {
  const frame = start();
  let pending = session.step(frame, combatInput.log(10, 200, r4sSwordTower(90)));
  for (const [index, [, line]] of r4sSwordTethers().entries()) {
    pending = session.step(pending, combatInput.log(11 + index, 300 + index, line));
  }
  expect(pending.alerts).toEqual([]);
  const input = { ...reply(frame, r4sSwordPositions, 500), sequence: 50 };
  expect(session.step(pending, input).alerts).toMatchObject([
    { messageKey: "swordsRoute", durationMs: 23817 },
  ]);
});
it.each([
  { positions: r4sSwordPositions.slice(0, 7) },
  {
    positions: [
      ...r4sSwordPositions.slice(0, 7),
      { actorId: "40000020", bnpcId: 17327, x: 110, y: 145, sampledAtMs: 150 },
    ],
  },
  { positions: [] },
])("does not guess a route from an incomplete or nonconsecutive sword set", ({ positions }) => {
  const frame = start();
  expect(advance(session.step(frame, reply(frame, positions)), 90).current.alerts).toEqual([]);
});
it.each(["", 100] as const)("does not guess the player's side from %s", (x) => {
  const frame = start();
  expect(advance(session.step(frame, reply(frame)), x).current.alerts).toEqual([]);
});
it.each(["wipe", "phase", "repeat", "sourceLost"] as const)(
  "discards old discovery after %s",
  (reason) => {
    const frame = start();
    let cancelled;
    if (reason === "sourceLost") {
      cancelled = session.step(frame, { kind: "sourceLost", sequence: 4, elapsedMs: 120 });
    } else {
      const lines = {
        wipe: "Director 21:80034E6C:4000000F:4D0:00:00:00",
        phase: combatInput.cast("9AB9", r4sBoss),
        repeat: combatInput.cast("9616", r4sBoss),
      };
      cancelled = session.step(frame, combatInput.log(4, 120, lines[reason]));
    }
    const settled = session.step(cancelled, { ...reply(frame), sequence: 5 });
    expect(advance(settled, 90).current.alerts).toEqual([]);
  },
);

type TetherInput = readonly [number, string];
function collect(events: readonly TetherInput[], x = 90) {
  const frame = start();
  return advance(session.step(frame, reply(frame)), x, events).frames.flatMap((current) =>
    current.alerts.map((alert) => ({
      atMs: current.elapsedMs,
      key: alert.messageKey,
      values: alert.values,
    })),
  );
}
const recorded = recordings.map((recording) => ({
  fight: recording.fight,
  events: recording.events.map((event): TetherInput => {
    const [atMs, id, source, target] = event;
    if (
      typeof atMs !== "number" ||
      typeof id !== "string" ||
      typeof source !== "number" ||
      typeof target !== "number"
    ) {
      throw new Error("Invalid R4S recording fixture");
    }
    return [atMs, r4sSwordTether(atMs, id, source, target)];
  }),
}));
const routes: Record<number, readonly [string, string]> = {
  55: ["2 => 1 => 3 => 4", "3 => 2 => 1 => 4"],
  60: ["2 => 4 => 1 => 3", "3 => 1 => 2 => 4"],
  61: ["3 => 4 => 1 => 2", "2 => 3 => 1 => 4"],
};
it.each(recorded)(
  "preserves both original warning times in FFLogs fight $fight",
  ({ fight, events }) => {
    for (const [sideIndex, x] of [90, 110].entries()) {
      const order = routes[fight]?.[sideIndex];
      if (order === undefined) {
        throw new Error("Missing expected route");
      }
      const alerts = collect(events, x);
      expect(alerts).toMatchObject([
        { atMs: events[5]?.[0], key: "swordsStart", values: { first: Number(order[0]) } },
        { atMs: events[17]?.[0], key: "swordsRoute", values: { order } },
      ]);
      expect(alerts).toHaveLength(2);
    }
  },
);
const omissions = recorded.flatMap((recording) =>
  Array.from({ length: 24 }, (_, index) => ({ ...recording, index })),
);
it.each(omissions)(
  "stops subsequent predictions when fight $fight tether $index is missing",
  ({ events, index }) => {
    const expected = collect(events).filter((alert) => alert.atMs < (events[index]?.[0] ?? 0));
    expect(collect(events.filter((_event, i) => i !== index))).toEqual(expected);
  },
);
it.each(omissions)(
  "ignores an identical duplicate of fight $fight tether $index",
  ({ events, index }) => {
    const repeated = events[index];
    if (repeated === undefined) {
      throw new Error("Missing tether");
    }
    expect(collect([...events.slice(0, index), repeated, ...events.slice(index)])).toEqual(
      collect(events),
    );
  },
);
it("ignores an old duplicate even when its edge fits a later triplet", () => {
  const events = recorded[0]?.events;
  const repeated = events?.[4];
  if (events === undefined || repeated === undefined) {
    throw new Error("Missing recording");
  }
  expect(
    collect([...events.slice(0, 15), [events[15]?.[0] ?? 0, repeated[1]], ...events.slice(15)]),
  ).toEqual(collect(events));
});
it.each(recorded)("accepts reversed ordering within each triplet in fight $fight", ({ events }) => {
  const reordered: TetherInput[] = [];
  for (let offset = 0; offset < events.length; offset += 3) {
    for (const index of [2, 1, 0]) {
      const event = events[offset + index];
      if (event === undefined) {
        throw new Error("Incomplete triplet");
      }
      reordered.push(event);
    }
  }
  expect(collect(reordered)).toEqual(collect(events));
});
it("rejects a wrong target even with all 24 source swords present", () => {
  const events = r4sSwordTethers();
  const first = events[0];
  if (first === undefined) {
    throw new Error("Missing tether");
  }
  events[0] = [first[0], r4sSwordTether(first[0], "0117", 1, 8)];
  expect(collect(events)).toEqual([]);
});
it("rejects a repeated opposite-side safe spot despite a valid player-side route", () => {
  const events = r4sSwordTethers();
  // Repeat the first right triplet's sources and preserve the following triplet's targets.
  events[9] = [6300, r4sSwordTether(6300, "0118", 6, 1)];
  events[12] = [8300, r4sSwordTether(8300, "0118", 1, 6)];
  expect(collect(events)).toMatchObject([{ key: "swordsStart" }]);
});
it("does not announce expired predictions when the side arrives late", () => {
  const frame = start();
  let current = session.step(frame, reply(frame));
  for (const [index, [atMs, line]] of r4sSwordTethers().entries()) {
    current = session.step(current, combatInput.log(11 + index, atMs, line));
    expect(current.alerts).toEqual([]);
  }
  expect(session.step(current, combatInput.log(50, 40000, r4sSwordTower(90))).alerts).toEqual([]);
});
it("uses the remaining start duration when the side arrives late", () => {
  const frame = start();
  let current = session.step(frame, reply(frame));
  for (const [index, [atMs, line]] of r4sSwordTethers(1).entries()) {
    current = session.step(current, combatInput.log(11 + index, atMs, line));
  }
  expect(session.step(current, combatInput.log(50, 3300, r4sSwordTower(90))).alerts).toMatchObject([
    { messageKey: "swordsStart", durationMs: 7000 },
  ]);
});

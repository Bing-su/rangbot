import { combatInput } from "$project/tests/helpers/combat-input";
import { replay } from "$src/engine/replay";
import { session } from "$src/engine/session/session";
// Test both sides of an asymmetric execution window and a repeated alert.
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const time = "2026-11-02T12:00:00.000+09:00",
  execution = (id: string, index = 0, actorId = "40000001") =>
    [
      "22",
      time,
      actorId,
      "Boss",
      id,
      "Action",
      "10000001",
      "Player",
      ...Array<string>(36).fill("0"),
      "ABCD",
      String(index),
      "2",
      "00",
      "",
      "01",
      id,
      id,
      "0.600",
      "8D5A",
      "0123456789abcdef",
    ].join("|"),
  definition = (additionalEvents = "") => ({
    timeline: `timeline 2 "Execution anchor" {
      start "Ability" id="AAAA"
	phase main {      step main {
        enter "Ability" id="AAAA" resume-at=1
        event anchor 10 name="Anchor" visible=#false {
          sync 10 "Ability" id="BBBB" sourceId="40000001" before=1 after=2
			}
        event later 20 name="Later"
        ${additionalEvents}
		}
	}
}`,
    zoneId: "123",
  }),
  origin = (frame: ReturnType<typeof session.create>) =>
    frame.structured?.frame.clocks.find(({ id }) => id !== "fight")?.originMs,
  start = (encounter = definition()) =>
    replay.run(encounter, [
      { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, zoneId: "123" },
      { elapsedMs: 1000, kind: "log", line: execution("AAAA"), sequence: 2 },
    ]).current;

describe("execution synchronization", () => {
  it.each([
    [8900, 0],
    [9000, -1000],
    [11_999, 1999],
    [12_000, 0],
    [12_100, 0],
  ])("applies precise half-open asymmetric windows at %ims", (elapsedMs, originMs) => {
    const updated = session.step(start(), {
      elapsedMs,
      kind: "log",
      line: execution("BBBB"),
      sequence: 3,
    });
    expect(origin(updated)).toBe(originMs);
  });

  it("does not sync when a later target row crosses the opening edge of the window", () => {
    const boss = { id: "40000001", name: "Boss" };
    const first = combatInput.action("BBBB", boss, { actionSequence: "A1" });
    const sibling = combatInput.action("BBBB", boss, {
      actionSequence: "000000a1",
      targetIndex: 1,
      targetCount: 2,
    });
    const next = combatInput.action("BBBB", boss, {
      actionSequence: "A2",
      targetIndex: 1,
      targetCount: 2,
    });
    const result = replay.run(definition(), [
      combatInput.zone(1, 0, "123"),
      combatInput.log(2, 1000, execution("AAAA")),
      combatInput.log(3, 8999, first),
      combatInput.log(4, 9000, sibling),
      combatInput.log(5, 9001, next),
    ]);

    expect(result.frames.slice(-3).map(origin)).toEqual([0, 0, -999]);
  });

  it("uses the first received target from the matched source and selects the earliest-ending anchor", () => {
    const laterTarget = session.step(start(), {
        elapsedMs: 9000,
        kind: "log",
        line: execution("BBBB", 1),
        sequence: 3,
      }),
      otherActor = session.step(start(), {
        elapsedMs: 9000,
        kind: "log",
        line: execution("BBBB", 0, "40000002"),
        sequence: 3,
      }),
      ambiguous = start(
        definition(`event "other" 11 name="Other anchor" visible=#false {
    sync 11 "Ability" id="BBBB" before=2 after=2
}
`),
      );
    expect(origin(laterTarget)).toBe(-1000);
    const remainingTarget = session.step(laterTarget, {
      elapsedMs: 9500,
      kind: "log",
      line: execution("BBBB"),
      sequence: 4,
    });
    expect(origin(remainingTarget)).toBe(-1000);
    expect(origin(otherActor)).toBe(0);
    const corrected = session.step(ambiguous, {
      elapsedMs: 9000,
      kind: "log",
      line: execution("BBBB"),
      sequence: 3,
    });
    expect(origin(corrected)).toBe(-1000);
    expect(origin(ambiguous)).toBe(0);
  });

  it("rearms timeline alerts when an execution restarts their sequence", () => {
    const result = replay.run(
      {
        ...definition(`reaction "repeat" {
          on "Ability" id="CCCC"
          on "Ability" id="BBBB"
          event "repeat" 1 name="Repeat"
        }`),
        timelineTriggers: [
          { beforeMs: 0, entryId: "main/main/reaction/repeat/repeat", messageKey: "repeat" },
        ],
      },
      [
        { elapsedMs: 0, kind: "zoneSnapshot", sequence: 1, zoneId: "123" },
        { elapsedMs: 1000, kind: "log", line: execution("AAAA"), sequence: 2 },
        { elapsedMs: 2000, kind: "log", line: execution("CCCC"), sequence: 3 },
        { elapsedMs: 3000, kind: "tick", sequence: 4 },
        { elapsedMs: 10_000, kind: "log", line: execution("BBBB"), sequence: 5 },
        { elapsedMs: 11_000, kind: "tick", sequence: 6 },
      ],
    );
    expect(result.frames.map((frame) => frame.alerts.map((alert) => alert.messageKey))).toEqual([
      [],
      [],
      [],
      ["repeat"],
      [],
      ["repeat"],
    ]);
  });
});

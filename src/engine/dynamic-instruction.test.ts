import { dynamic } from "$project/tests/fixtures/dynamic-instructions/encounter";
// Synthetic times and sequence numbers are explicit.
import { describe, expect, it, vi } from "vite-plus/test";

import { session } from "./session/session";

vi.setConfig({ testTimeout: 5000 });

const zone = "[12:00:00.000] Territory 01:123:Example",
  cast = (seconds: number) =>
    `[12:00:00.000] StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:${seconds}:0:0:0:0`,
  enter = () =>
    session.step(session.create(dynamic), { elapsedMs: 0, kind: "log", line: zone, sequence: 1 });

describe("event-derived visual alerts", () => {
  it("resolves and snapshots the matching text and diagram at the triggering event", () => {
    const queued = session.step(enter(), { elapsedMs: 1, kind: "log", line: cast(3), sequence: 2 }),
      second = session.step(queued, { elapsedMs: 2, kind: "log", line: cast(5), sequence: 3 }),
      due = session.step(second, { elapsedMs: 1002, kind: "tick", sequence: 4 });
    expect(due.alerts.map((alert) => alert.messageKey)).toEqual(["moveLeft", "moveRight"]);
    expect(due.alerts[0]?.instruction?.kind).toBe("canvasScene");
    expect(due.alerts[0]?.instruction).not.toEqual(due.alerts[1]?.instruction);
    expect(session.step(second, { elapsedMs: 3, kind: "sourceLost", sequence: 4 }).pending).toEqual(
      [],
    );
  });

  it("falls back to the declared unknown text without guessing a diagram", () => {
    const queued = session.step(enter(), { elapsedMs: 1, kind: "log", line: cast(7), sequence: 2 }),
      due = session.step(queued, { elapsedMs: 1001, kind: "tick", sequence: 3 });
    expect(due.alerts).toEqual([
      { dueMs: 1001, instruction: undefined, messageKey: "directionUnknown" },
    ]);
  });

  it.each([
    { instruction: undefined, messageKey: "notDeclared" },
    { instruction: { kind: "invalid" }, messageKey: "moveLeft" },
  ])("isolates invalid cast output $messageKey", (output) => {
    const bad = {
        ...dynamic,
        triggers: [{ ...dynamic.triggers[0], resolve: () => output }, ...dynamic.triggers],
      },
      entered = session.step(session.create(bad), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      next = session.step(entered, { elapsedMs: 1, kind: "log", line: cast(3), sequence: 2 });
    expect(next.sequence).toBe(2);
    expect(next.contentFailures).toEqual([
      { hook: "castResolve", messageKey: "directionUnknown", reason: "invalidResult" },
    ]);
    expect(next.pending).toMatchObject([{ messageKey: "moveLeft" }]);
    expect(entered.pending).toEqual([]);
    expect(entered.sequence).toBe(1);
  });
});

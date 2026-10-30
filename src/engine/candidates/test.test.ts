/* oxlint-disable no-magic-numbers -- Times and sequences describe a synthetic test session. */
import { describe, expect, it } from "vite-plus/test";

import session from "../session";
import testEncounter from "./test";

const timestamp = "2026-10-30T12:00:00.0000000+09:00",
  checksum = "0123456789abcdef",
  zone = `01|${timestamp}|86|Middle La Noscea|${checksum}`,
  echo = (text: string) => `00|${timestamp}|0038||${text}|${checksum}`;

describe("Summerford test candidate", () => {
  it("starts the timeline on the original echo and emits the delayed test alert", () => {
    const initial = session.create(testEncounter),
      entered = session.step(initial, { elapsedMs: 0, kind: "log", line: zone, sequence: 1 }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 2,
      }),
      requested = session.step(synced, {
        elapsedMs: 2000,
        kind: "log",
        line: echo("cactbot test trigger countdown"),
        sequence: 3,
      }),
      due = session.step(requested, { elapsedMs: 4000, kind: "tick", sequence: 4 });
    expect(session.upcoming(synced, 2)).toEqual([
      { id: "angryDummy", remainingMs: 6000 },
      { id: "longCastbar", remainingMs: 10_000 },
    ]);
    expect(due.alerts).toEqual([
      { dueMs: 4000, instruction: undefined, messageKey: "triggerCountdown" },
    ]);
  });

  it("ignores the same text from non-echo chat or another zone", () => {
    const entered = session.step(session.create(testEncounter), {
        elapsedMs: 0,
        kind: "log",
        line: zone,
        sequence: 1,
      }),
      otherChannel = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: `00|${timestamp}|0039||testNetRegexTimeline|${checksum}`,
        sequence: 2,
      }),
      away = session.step(otherChannel, {
        elapsedMs: 2,
        kind: "log",
        line: `01|${timestamp}|123|Other|${checksum}`,
        sequence: 3,
      }),
      wrongZone = session.step(away, {
        elapsedMs: 3,
        kind: "log",
        line: echo("testNetRegexTimeline"),
        sequence: 4,
      });
    expect(session.upcoming(otherChannel, 2)).toEqual([]);
    expect(session.upcoming(wrongZone, 2)).toEqual([]);
  });
});

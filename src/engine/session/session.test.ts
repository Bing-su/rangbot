// Fixed event times and sequences make ordering and resets explicit.
import { describe, expect, it, vi } from "vite-plus/test";

import { session } from "./session";

vi.setConfig({ testTimeout: 5000 });

const parsedAbility = (index: number) =>
  `[23:52:29.585] ActionEffect 15:10000001:Player:406F:Action:40000001:Dummy:722003:858E0000:1B:406F8000:0:0:0:0:0:0:0:0:0:0:0:0:44:44:0:10000:::253.56:-214.08:105.98:-2.43:206712:206712:10000:10000:::245.39:-238.26:111.49:0.42:002118CF:${index}:2:00::01:406F:406F:0.600:8D5A`;

describe("timeline triggers", () => {
  it("rejects timeline triggers with neither visible nor audible output", () => {
    expect(() =>
      session.create({
        entries: [{ id: "event", offsetMs: 1000 }],
        timelineTriggers: [{ beforeMs: 0, display: false, entryId: "event", messageKey: "event" }],
        zoneId: "86",
      }),
    ).toThrow(/invisible trigger/);
  });
  it("rejects a measured wait without its value key", () => {
    expect(() =>
      session.create({
        entries: [{ id: "cast", offsetMs: 1000 }],
        timelineTriggers: [{ beforeMs: 0, entryId: "cast", messageKey: "elapsed", waitMs: 1000 }],
        zoneId: "326",
      }),
    ).toThrow(/measured wait/);
  });
  it("rejects zero display duration and unsafe expiration times", () => {
    const encounter = {
        chatTriggers: [{ code: "38", delayMs: 0, durationMs: 0, messageKey: "a", text: "go" }],
        entries: [],
        zoneId: "326",
      },
      valid = session.create({
        ...encounter,
        chatTriggers: [{ ...encounter.chatTriggers[0], durationMs: 2 }],
      }),
      entered = session.step(valid, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      });
    expect(() => session.create(encounter)).toThrow("Too small: expected number to be >0");
    expect(() =>
      session.step(entered, {
        elapsedMs: Number.MAX_SAFE_INTEGER,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::go",
        sequence: 2,
      }),
    ).toThrow(/expiration/);
  });
  it("rearms only the timeline alerts reached again by an explicit backward jump", () => {
    const encounter = {
        chatJumps: [
          {
            code: "38",
            offsetMs: 5000,
            targetMs: 2000,
            text: "jump",
            windowAfterMs: 0,
            windowBeforeMs: 0,
          },
        ],
        chatSync: [{ code: "38", offsetMs: 0, text: "start" }],
        entries: [
          { id: "once", offsetMs: 1000 },
          { id: "loop", offsetMs: 3000 },
        ],
        timelineTriggers: [
          { beforeMs: 0, entryId: "once", messageKey: "once" },
          { beforeMs: 0, entryId: "loop", messageKey: "loop" },
        ],
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      started = session.step(entered, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::start",
        sequence: 2,
      }),
      first = session.step(started, { elapsedMs: 3000, kind: "tick", sequence: 3 }),
      jumped = session.step(first, {
        elapsedMs: 5000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::jump",
        sequence: 4,
      }),
      repeated = session.step(jumped, { elapsedMs: 6000, kind: "tick", sequence: 5 });
    expect(first.alerts.map((alert) => alert.messageKey)).toEqual(["once", "loop"]);
    expect(repeated.alerts.map((alert) => alert.messageKey)).toEqual(["loop"]);
  });
  it("rejects unknown entries and lead times before the timeline begins", () => {
    const encounter = {
      entries: [{ id: "mechanic", offsetMs: 6000 }],
      timelineTriggers: [{ beforeMs: 2000, entryId: "missing", messageKey: "stack" }],
      zoneId: "326",
    };
    expect(() => session.create(encounter)).toThrow(/invalid entry/);
    expect(() =>
      session.create({
        ...encounter,
        timelineTriggers: [{ beforeMs: 7000, entryId: "mechanic", messageKey: "stack" }],
      }),
    ).toThrow(/lead time/);
  });
  it("fires timeline alerts once across resync, and rearms them on a new pull", () => {
    const initial = session.create({
        entries: [{ id: "mechanic", offsetMs: 6000 }],
        resyncs: [{ abilityId: "ABC", offsetMs: 5000, windowMs: 2000 }],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        timelineTriggers: [{ beforeMs: 2000, entryId: "mechanic", messageKey: "stack" }],
        zoneId: "326",
      }),
      zone = "[12:00:00.000] Territory 01:326:Zone",
      opening = "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
      anchor =
        "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
      entered = session.step(initial, { elapsedMs: 0, kind: "log", line: zone, sequence: 1 }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: opening,
        sequence: 2,
      }),
      before = session.step(synced, { elapsedMs: 4999, kind: "tick", sequence: 3 }),
      due = session.step(before, { elapsedMs: 5000, kind: "tick", sequence: 4 }),
      back = session.step(due, { elapsedMs: 7000, kind: "log", line: anchor, sequence: 5 }),
      repeated = session.step(back, { elapsedMs: 8000, kind: "tick", sequence: 6 }),
      reset = session.step(repeated, { elapsedMs: 9000, kind: "reset", sequence: 7 }),
      restarted = session.step(reset, {
        elapsedMs: 10_000,
        kind: "log",
        line: opening,
        sequence: 8,
      }),
      nextPull = session.step(restarted, { elapsedMs: 14_000, kind: "tick", sequence: 9 });
    expect(before.alerts).toEqual([]);
    expect(due.alerts).toEqual([{ dueMs: 5000, instruction: undefined, messageKey: "stack" }]);
    expect(back.alerts).toEqual([]);
    expect(repeated.alerts).toEqual([]);
    expect(nextPull.alerts).toEqual([
      { dueMs: 14_000, instruction: undefined, messageKey: "stack" },
    ]);
  });

  it("does not emit timeline alerts skipped by a resync", () => {
    const initial = session.create({
        entries: [{ id: "mechanic", offsetMs: 6000 }],
        resyncs: [{ abilityId: "ABC", offsetMs: 5000, windowMs: 3000 }],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        timelineTriggers: [{ beforeMs: 2000, entryId: "mechanic", messageKey: "stack" }],
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      }),
      jumped = session.step(synced, {
        elapsedMs: 4000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 3,
      }),
      next = session.step(jumped, { elapsedMs: 5000, kind: "tick", sequence: 4 });
    expect(jumped.alerts).toEqual([]);
    expect(next.alerts).toEqual([]);
  });
});
describe("ability-execution synchronization", () => {
  it("resynchronizes execution anchors only within their configured window", () => {
    const encounter = {
        abilityResyncs: [{ abilityId: "406F", offsetMs: 5000, windowMs: 1000 }],
        chatSync: [{ code: "38", offsetMs: 0, text: "start" }],
        entries: [{ id: "next", offsetMs: 9000 }],
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      started = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::start",
        sequence: 2,
      }),
      early = session.step(started, {
        elapsedMs: 4999,
        kind: "log",
        line: parsedAbility(0),
        sequence: 3,
      }),
      valid = session.step(early, {
        elapsedMs: 5000,
        kind: "log",
        line: parsedAbility(0),
        sequence: 4,
      }),
      other = session.step(valid, {
        elapsedMs: 5500,
        kind: "log",
        line: parsedAbility(1),
        sequence: 5,
      });
    expect(early.timeline.originMs).toBe(1000);
    expect(valid.timeline.originMs).toBe(0);
    expect(other.timeline.originMs).toBe(0);
  });
  it("uses the first target of an ability, not its cast or later targets", () => {
    const encounter = {
        entries: [{ id: "next", offsetMs: 5000 }],
        syncAbilityExecutionId: "406F",
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      cast = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:10000001:Player:406F:Action:40000001:Dummy:1.00:0:0:0:0",
        sequence: 2,
      }),
      other = session.step(cast, {
        elapsedMs: 2000,
        kind: "log",
        line: parsedAbility(1),
        sequence: 3,
      }),
      executed = session.step(other, {
        elapsedMs: 3000,
        kind: "log",
        line: parsedAbility(0),
        sequence: 4,
      });
    expect(session.upcoming(cast, 1)).toEqual([]);
    expect(session.upcoming(other, 1)).toEqual([]);
    expect(session.upcoming(executed, 1)).toEqual([{ id: "next", remainingMs: 5000 }]);
  });
});

describe("chat trigger resolvers", () => {
  it("does not run a suppressed resolver and provides a frozen context", () => {
    const calls: string[] = [],
      encounter = {
        chatTriggers: [
          {
            code: "38",
            delayMs: 0,
            messageKey: "test",
            resolve: (context: { logLanguage: string }) => {
              calls.push(context.logLanguage);
              return { language: context.logLanguage };
            },
            suppressMs: 5000,
            text: "test",
          },
        ],
        entries: [],
        zoneId: "326",
      },
      entered = session.step(session.create(encounter, { logLanguage: "ko" }), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      first = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::test",
        sequence: 2,
      }),
      second = session.step(first, {
        elapsedMs: 2,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::test",
        sequence: 3,
      });
    expect(Object.isFrozen(first.context)).toBe(true);
    expect(calls).toEqual(["ko"]);
    expect(second.alerts).toEqual([]);
  });
  it("isolates invalid resolver values without suppressing another matching rule", () => {
    const encounter = {
        chatTriggers: [
          {
            code: "38",
            delayMs: 0,
            messageKey: "test",
            resolve: () => ({ bad: { nested: true } }),
            suppressMs: 10,
            suppressionKey: "shared",
            text: "test",
          },
          {
            code: "38",
            delayMs: 0,
            messageKey: "valid",
            suppressMs: 10,
            suppressionKey: "shared",
            text: "test",
          },
        ],
        entries: [],
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      next = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] ChatLog 00:38::test",
        sequence: 2,
      });
    expect(next.contentFailures).toEqual([
      { hook: "chatResolve", messageKey: "test", reason: "invalidResult" },
    ]);
    expect(next.alerts).toMatchObject([{ messageKey: "valid" }]);
    expect(next.sequence).toBe(2);
    expect(entered.sequence).toBe(1);
    expect(entered.pending).toEqual([]);
  });
});
describe("pending alert delivery", () => {
  it("partitions pending alerts at the exact deadline without changing the previous queue", () => {
    const initial = session.create({ entries: [], zoneId: "326" }),
      pending = [
        { dueMs: 30, instruction: undefined, messageKey: "future" },
        { dueMs: 20, instruction: undefined, messageKey: "first-at-deadline" },
        { dueMs: 10, instruction: undefined, messageKey: "overdue" },
        { dueMs: 20, instruction: undefined, messageKey: "second-at-deadline" },
      ],
      previous = { ...initial, pending },
      result = session.step(previous, { elapsedMs: 20, kind: "tick", sequence: 1 });
    // Equal-time alerts preserve insertion order while future work stays queued.
    expect(result.alerts.map((alert) => alert.messageKey)).toEqual([
      "overdue",
      "first-at-deadline",
      "second-at-deadline",
    ]);
    expect(result.pending.map((alert) => alert.messageKey)).toEqual(["future"]);
    expect(previous.pending.map((alert) => alert.messageKey)).toEqual([
      "future",
      "first-at-deadline",
      "overdue",
      "second-at-deadline",
    ]);
  });
});

describe("encounter session", () => {
  it("replays network-format zone and cast events through the same session", () => {
    const initial = session.create({
        entries: [{ id: "next", offsetMs: 1000 }],
        syncAbilityId: "ABCD",
        syncOffsetMs: 0,
        triggers: [{ abilityId: "ABCD", delayMs: 0, messageKey: "alert" }],
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "01|2026-10-30T12:00:00.1234567+09:00|326|Example|0123456789abcdef",
        sequence: 1,
      }),
      cast = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "20|2026-10-30T12:00:01.1234567+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef",
        sequence: 2,
      });
    expect(session.upcoming(cast, 1)).toStrictEqual([{ id: "next", remainingMs: 1000 }]);
    expect(cast.alerts).toStrictEqual([{ dueMs: 1, instruction: undefined, messageKey: "alert" }]);
  });

  it("synchronizes only in the selected zone and resets after source loss", () => {
    const initial = session.create({
        entries: [{ id: "next", offsetMs: 9000 }],
        syncAbilityId: "f63",
        syncOffsetMs: 5000,
        zoneId: "326",
      }),
      cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      beforeZone = session.step(initial, { elapsedMs: 1000, kind: "log", line: cast, sequence: 1 }),
      entered = session.step(beforeZone, {
        elapsedMs: 2000,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 2,
      }),
      synced = session.step(entered, { elapsedMs: 3000, kind: "log", line: cast, sequence: 3 }),
      repeatedZone = session.step(synced, {
        elapsedMs: 4000,
        kind: "log",
        line: "[14:13:18.000] Territory 01:326:Kugane Ohashi",
        sequence: 4,
      }),
      lost = session.step(repeatedZone, { elapsedMs: 5000, kind: "sourceLost", sequence: 5 });

    expect(session.upcoming(beforeZone, 5)).toStrictEqual([]);
    expect(session.upcoming(repeatedZone, 5)).toStrictEqual([{ id: "next", remainingMs: 3000 }]);
    expect(session.upcoming(lost, 5)).toStrictEqual([]);
    expect(lost.zoneId).toBeUndefined();
    expect(session.upcoming(synced, 5)).toStrictEqual([{ id: "next", remainingMs: 4000 }]);
  });

  it("rejects malformed and out-of-order input without changing the prior session", () => {
    const initial = session.create({
        entries: [],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        zoneId: "326",
      }),
      current = session.step(initial, {
        elapsedMs: 1000,
        kind: "log",
        line: "unrelated",
        sequence: 2,
      });
    expect(() =>
      session.step(current, {
        elapsedMs: 2000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:missing",
        sequence: 3,
      }),
    ).toThrow(/Invalid supported/);
    expect(() =>
      session.step(current, { elapsedMs: 2000, kind: "log", line: "unrelated", sequence: 2 }),
    ).toThrow(/out of order/);
    expect(() =>
      session.step(current, { elapsedMs: 999, kind: "sourceLost", sequence: 3 }),
    ).toThrow(/out of order/);
    expect(current.sequence).toBe(2);
  });

  it("advances without logs and clears a failed pull without losing the zone", () => {
    const initial = session.create({
        entries: [{ id: "next", offsetMs: 5000 }],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 1000,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 2000,
        kind: "log",
        line: "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      }),
      ticking = session.step(synced, { elapsedMs: 4000, kind: "tick", sequence: 3 }),
      reset = session.step(ticking, { elapsedMs: 5000, kind: "reset", sequence: 4 });

    expect(session.upcoming(ticking, 5)).toStrictEqual([{ id: "next", remainingMs: 3000 }]);
    expect(session.upcoming(reset, 5)).toStrictEqual([]);
    expect(reset.zoneId).toBe("326");
  });

  it("keeps the first anchor until a zone change or source loss", () => {
    const initial = session.create({
        entries: [{ id: "next", offsetMs: 9000 }],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        zoneId: "326",
      }),
      zone = "[14:13:17.993] Territory 01:326:Kugane Ohashi",
      otherZone = "[14:13:17.993] Territory 01:31F:Other",
      cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      entered = session.step(initial, { elapsedMs: 1000, kind: "log", line: zone, sequence: 1 }),
      synced = session.step(entered, { elapsedMs: 2000, kind: "log", line: cast, sequence: 2 }),
      repeated = session.step(synced, { elapsedMs: 3000, kind: "log", line: cast, sequence: 3 }),
      left = session.step(repeated, { elapsedMs: 4000, kind: "log", line: otherZone, sequence: 4 }),
      wrongZone = session.step(left, { elapsedMs: 5000, kind: "log", line: cast, sequence: 5 }),
      lost = session.step(wrongZone, { elapsedMs: 6000, kind: "sourceLost", sequence: 6 }),
      reentered = session.step(lost, { elapsedMs: 7000, kind: "log", line: zone, sequence: 7 }),
      recovered = session.step(reentered, {
        elapsedMs: 8000,
        kind: "log",
        line: cast,
        sequence: 8,
      });

    expect(session.upcoming(repeated, 5)).toStrictEqual([{ id: "next", remainingMs: 8000 }]);
    expect(session.upcoming(wrongZone, 5)).toStrictEqual([]);
    expect(session.upcoming(recovered, 5)).toStrictEqual([{ id: "next", remainingMs: 9000 }]);
  });

  it("delivers delayed alerts once in due order and cancels them on reset", () => {
    const initial = session.create({
        entries: [],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        triggers: [
          { abilityId: "F63", delayMs: 2000, messageKey: "late" },
          { abilityId: "f63", delayMs: 1000, messageKey: "early" },
        ],
        zoneId: "326",
      }),
      cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 1,
      }),
      queued = session.step(entered, { elapsedMs: 1000, kind: "log", line: cast, sequence: 2 }),
      due = session.step(queued, { elapsedMs: 4000, kind: "tick", sequence: 3 }),
      next = session.step(due, { elapsedMs: 4001, kind: "tick", sequence: 4 }),
      queuedAgain = session.step(next, { elapsedMs: 5000, kind: "log", line: cast, sequence: 5 }),
      reset = session.step(queuedAgain, { elapsedMs: 7000, kind: "reset", sequence: 6 }),
      afterReset = session.step(reset, { elapsedMs: 8000, kind: "tick", sequence: 7 }),
      left = session.step(queuedAgain, {
        elapsedMs: 7000,
        kind: "log",
        line: "[14:13:17.993] Territory 01:31F:Other",
        sequence: 6,
      }),
      lost = session.step(queuedAgain, { elapsedMs: 7000, kind: "sourceLost", sequence: 6 });

    expect(queued.alerts).toStrictEqual([]);
    expect(due.alerts).toStrictEqual([
      { dueMs: 2000, instruction: undefined, messageKey: "early" },
      { dueMs: 3000, instruction: undefined, messageKey: "late" },
    ]);
    expect(next.alerts).toStrictEqual([]);
    expect(reset.alerts).toStrictEqual([]);
    expect(afterReset.alerts).toStrictEqual([]);
    expect([left.alerts, left.pending, lost.alerts, lost.pending]).toStrictEqual([[], [], [], []]);
  });

  it("delivers a zero-delay trigger immediately only in its configured zone", () => {
    const initial = session.create({
        entries: [],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        triggers: [{ abilityId: "F63", delayMs: 0, messageKey: "now" }],
        zoneId: "326",
      }),
      cast = "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      outside = session.step(initial, { elapsedMs: 0, kind: "log", line: cast, sequence: 1 }),
      entered = session.step(outside, {
        elapsedMs: 1,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 2,
      }),
      matched = session.step(entered, { elapsedMs: 2, kind: "log", line: cast, sequence: 3 });
    expect(outside.alerts).toStrictEqual([]);
    expect(matched.alerts).toStrictEqual([{ dueMs: 2, instruction: undefined, messageKey: "now" }]);
    expect(matched.pending).toStrictEqual([]);
  });

  it("validates and delivers an oriented 3×3 instruction with its text key", () => {
    const instruction = { column: 2, kind: "arenaGrid3x3", north: "top", row: 0 },
      encounter = {
        entries: [],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        triggers: [{ abilityId: "F63", delayMs: 1000, instruction, messageKey: "northEast" }],
        zoneId: "326",
      },
      initial = session.create(encounter),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[14:13:17.993] Territory 01:326:Kugane Ohashi",
        sequence: 1,
      }),
      queued = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      }),
      matched = session.step(queued, { elapsedMs: 1001, kind: "tick", sequence: 3 });

    expect(queued.alerts).toStrictEqual([]);
    expect(matched.alerts).toStrictEqual([{ dueMs: 1001, instruction, messageKey: "northEast" }]);
    expect(() =>
      session.create({
        ...encounter,
        triggers: [{ ...encounter.triggers[0], instruction: { ...instruction, column: 3 } }],
      }),
    ).toThrow("Too big: expected number to be <=2");
    expect(() =>
      session.create({
        ...encounter,
        triggers: [{ ...encounter.triggers[0], instruction: { ...instruction, north: undefined } }],
      }),
    ).toThrow(/Invalid option: expected one of.*top.*right.*bottom.*left/);
  });

  it("resynchronizes only when a cast matches an anchor's time window", () => {
    const initial = session.create({
        entries: [{ id: "next", offsetMs: 9000 }],
        resyncs: [{ abilityId: "ABC", offsetMs: 5000, windowMs: 1000 }],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        zoneId: "326",
      }),
      zone = "[14:13:17.993] Territory 01:326:Kugane Ohashi",
      opening =
        "[12:47:23.174] StartsCasting 14:40024FC4:Boss:F63:Carnage:40024FC4:Boss:4.70:0:0:0:0",
      anchor =
        "[12:47:23.174] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
      entered = session.step(initial, { elapsedMs: 0, kind: "log", line: zone, sequence: 1 }),
      synced = session.step(entered, { elapsedMs: 1000, kind: "log", line: opening, sequence: 2 }),
      tooEarly = session.step(synced, { elapsedMs: 4999, kind: "log", line: anchor, sequence: 3 }),
      boundary = session.step(tooEarly, {
        elapsedMs: 5000,
        kind: "log",
        line: anchor,
        sequence: 4,
      }),
      late = session.step(synced, { elapsedMs: 6500, kind: "log", line: anchor, sequence: 3 });

    expect(tooEarly.timeline.originMs).toBe(1000);
    expect(boundary.timeline.originMs).toBe(0);
    expect(late.timeline.originMs).toBe(1500);
    expect(session.upcoming(late, 1)).toStrictEqual([{ id: "next", remainingMs: 4000 }]);
  });

  it("rejects ambiguous matching anchors instead of choosing one", () => {
    const initial = session.create({
        entries: [],
        resyncs: [
          { abilityId: "ABC", offsetMs: 5000, windowMs: 1000 },
          { abilityId: "ABC", offsetMs: 5100, windowMs: 1000 },
        ],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      synced = session.step(entered, {
        elapsedMs: 1000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      });
    expect(() =>
      session.step(synced, {
        elapsedMs: 6000,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:ABC:Anchor:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 3,
      }),
    ).toThrow(/Ambiguous/);
    expect(synced.timeline.originMs).toBe(1000);
  });
});

describe("trigger conditions", () => {
  it("evaluates TypeScript trigger conditions against the parsed cast", () => {
    const initial = session.create({
        entries: [],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        triggers: [
          {
            abilityId: "F63",
            condition: (event: { sourceId: string }) => Reflect.set(event, "sourceId", "40000000"),
            delayMs: 0,
            messageKey: "tamper",
          },
          {
            abilityId: "F63",
            condition: (event: { sourceId: string }) => event.sourceId === "40024FC4",
            delayMs: 0,
            messageKey: "boss",
          },
          {
            abilityId: "F63",
            condition: (event: { sourceId: string }) => event.sourceId === "40000000",
            delayMs: 0,
            messageKey: "other",
          },
        ],
        zoneId: "326",
      }),
      entered = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      cast = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      });
    expect(cast.alerts).toStrictEqual([{ dueMs: 1, instruction: undefined, messageKey: "boss" }]);
  });

  it("rejects trigger conditions that are not synchronous booleans", () => {
    const encounter = {
        entries: [],
        syncAbilityId: "F63",
        syncOffsetMs: 0,
        triggers: [{ abilityId: "F63", condition: () => "yes", delayMs: 0, messageKey: "bad" }],
        zoneId: "326",
      },
      entered = session.step(session.create(encounter), {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] Territory 01:326:Zone",
        sequence: 1,
      }),
      next = session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      });
    expect(next.contentFailures).toEqual([
      { hook: "castCondition", messageKey: "bad", reason: "invalidResult" },
    ]);
    expect(next.alerts).toEqual([]);
    expect(next.sequence).toBe(2);
    expect(entered.sequence).toBe(1);
  });
});

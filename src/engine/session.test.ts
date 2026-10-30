/* oxlint-disable no-magic-numbers -- Fixed event times and sequences make ordering and resets explicit. */
import { describe, expect, it } from "vite-plus/test";

import session from "./session";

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
    expect(left.alerts).toStrictEqual([]);
    expect(left.pending).toStrictEqual([]);
    expect(lost.alerts).toStrictEqual([]);
    expect(lost.pending).toStrictEqual([]);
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
    ).toThrow();
    expect(() =>
      session.create({
        ...encounter,
        triggers: [{ ...encounter.triggers[0], instruction: { ...instruction, north: undefined } }],
      }),
    ).toThrow();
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
      });
    expect(() =>
      session.step(entered, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] StartsCasting 14:40024FC4:Boss:F63:Open:40024FC4:Boss:4.70:0:0:0:0",
        sequence: 2,
      }),
    ).toThrow();
    expect(entered.sequence).toBe(1);
  });
});

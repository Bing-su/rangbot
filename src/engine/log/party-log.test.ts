import { session } from "$src/engine/session/session";
import { world } from "$src/engine/world/world";
import { describe, expect, it, vi } from "vite-plus/test";

import { parseLine } from "./parsed-log";

vi.setConfig({ testTimeout: 5000 });

describe("party records", () => {
  it("validates documented network and parsed party lists", () => {
    expect(parseLine("11|2026-10-30T12:00:00+09:00|2|10ff0001|10FF0002|0123456789abcdef")).toEqual({
      event: {
        kind: "party",
        members: ["10FF0001", "10FF0002"],
        time: "2026-10-30T12:00:00+09:00",
      },
      kind: "event",
    });
    expect(parseLine("[12:00:00.000] PartyList 0B:0")).toEqual({
      event: { kind: "party", members: [], time: "[12:00:00.000]" },
      kind: "event",
    });
    expect(parseLine("[12:00:00.000] PartyList 0B:2:10FF0001")).toEqual({ kind: "invalid" });
    expect(parseLine("[12:00:00.000] PartyList 0B:2:10FF0001:10ff0001")).toEqual({
      kind: "invalid",
    });
    expect(parseLine("11|2026-10-30T12:00:00+09:00|1|10FF0001|bad")).toEqual({ kind: "invalid" });
  });

  it("keeps party membership only while its source and territory are known", () => {
    const initial = session.create({ entries: [], zoneId: "86" }),
      beforeZone = session.step(initial, {
        elapsedMs: 0,
        kind: "log",
        line: "[12:00:00.000] PartyList 0B:1:10000001",
        sequence: 1,
      }),
      entered = session.step(beforeZone, {
        elapsedMs: 1,
        kind: "log",
        line: "[12:00:00.000] Territory 01:86:Example",
        sequence: 2,
      }),
      party = session.step(entered, {
        elapsedMs: 2,
        kind: "log",
        line: "[12:00:00.000] PartyList 0B:1:10000001",
        sequence: 3,
      }),
      reentered = session.step(party, {
        elapsedMs: 3,
        kind: "log",
        line: "[12:00:00.000] Territory 01:86:Example",
        sequence: 4,
      }),
      reset = session.step(party, { elapsedMs: 3, kind: "reset", sequence: 4 }),
      empty = session.step(reset, {
        elapsedMs: 4,
        kind: "log",
        line: "[12:00:00.000] PartyList 0B:0",
        sequence: 5,
      }),
      identified = session.step(party, {
        elapsedMs: 3,
        kind: "log",
        line: "[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player",
        sequence: 4,
      }),
      loss = session.step(reset, { elapsedMs: 4, kind: "sourceLost", sequence: 5 });
    expect(world.queries(beforeZone.world, 0).partyMembership()).toBeUndefined();
    expect(party.world.partyList).toEqual({ elapsedMs: 2, members: ["10000001"], sequence: 3 });
    expect(Object.isFrozen(party.world.partyList?.members)).toBe(true);
    expect(reentered.world.partyList?.members).toBeUndefined();
    expect(reset.world.partyList).toBe(party.world.partyList);
    expect(identified.world.partyList).toBe(party.world.partyList);
    expect(world.queries(empty.world, 4).partyMembership()).toEqual({
      elapsedMs: 4,
      members: [],
      sequence: 5,
    });
    expect(loss.world.partyList?.members).toBeUndefined();
  });
});

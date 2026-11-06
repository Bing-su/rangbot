import { session } from "$src/engine/session/session";
import { world } from "$src/engine/world/world";
import { describe, expect, it, vi } from "vite-plus/test";

import { parseLine } from "./parsed-log";

vi.setConfig({ testTimeout: 5000 });

describe("party records", () => {
  it.each(["network", "parsed"] as const)(
    "retains alliance IDs separately from the reported party count (%s)",
    (format) => {
      const members = Array.from({ length: 24 }, (_, index) =>
          (0x10000001 + index).toString(16).toUpperCase(),
        ),
        body = ["8", ...members],
        line =
          format === "network"
            ? `11|2026-10-30T12:00:00+09:00|${body.join("|")}|0123456789abcdef`
            : `[12:00:00.000] PartyList 0B:${body.join(":")}`;
      expect(parseLine(line)).toMatchObject({
        kind: "event",
        event: { kind: "party", partyCount: 8, members },
      });
      const tooMany = [...body, "10000019"],
        oversized =
          format === "network"
            ? `11|2026-10-30T12:00:00+09:00|${tooMany.join("|")}|0123456789abcdef`
            : `[12:00:00.000] PartyList 0B:${tooMany.join(":")}`;
      expect(parseLine(oversized)).toEqual({ kind: "invalid" });
      const entered = session.step(session.create({ zoneId: "86" }), {
          elapsedMs: 0,
          kind: "zoneSnapshot",
          zoneId: "86",
          sequence: 1,
        }),
        observed = session.step(entered, {
          elapsedMs: 1,
          kind: "log",
          line,
          sequence: 2,
        });
      expect(world.queries(observed.world, 1).partyMembership()).toMatchObject({
        partyCount: 8,
        members,
      });
    },
  );

  it("validates documented network and parsed party lists", () => {
    expect(parseLine("11|2026-10-30T12:00:00+09:00|2|10ff0001|10FF0002|0123456789abcdef")).toEqual({
      event: {
        kind: "party",
        partyCount: 2,
        members: ["10FF0001", "10FF0002"],
        time: "2026-10-30T12:00:00+09:00",
      },
      kind: "event",
    });
    expect(parseLine("[12:00:00.000] PartyList 0B:0")).toEqual({
      event: { kind: "party", members: [], partyCount: 0, time: "[12:00:00.000]" },
      kind: "event",
    });
    expect(parseLine("[12:00:00.000] PartyList 0B:2:10FF0001")).toEqual({ kind: "invalid" });
    expect(parseLine("[12:00:00.000] PartyList 0B:2:10FF0001:10ff0001")).toEqual({
      kind: "invalid",
    });
    expect(parseLine("11|2026-10-30T12:00:00+09:00|1|10FF0001|bad")).toEqual({ kind: "invalid" });
  });

  it("keeps party membership only while its source and territory are known", () => {
    const initial = session.create({ zoneId: "86" }),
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
    expect(party.world.partyList).toEqual({
      elapsedMs: 2,
      members: ["10000001"],
      partyCount: 1,
      sequence: 3,
    });
    expect(Object.isFrozen(party.world.partyList?.members)).toBe(true);
    expect(reentered.world.partyList?.members).toBeUndefined();
    expect(reset.world.partyList).toBe(party.world.partyList);
    expect(identified.world.partyList).toBe(party.world.partyList);
    expect(world.queries(empty.world, 4).partyMembership()).toEqual({
      elapsedMs: 4,
      members: [],
      partyCount: 0,
      sequence: 5,
    });
    expect(loss.world.partyList?.members).toBeUndefined();
  });
});

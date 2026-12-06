import { parseLine } from "$project/tests/helpers/parsed-log";
import { session } from "$src/engine/session/session";
import { world } from "$src/engine/world/world";
import { assert, integer, property, uniqueArray } from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const partyLines = (members: readonly string[], partyCount: number) => {
    const body = [partyCount.toString(), ...members];
    return [
      {
        line: `11|2026-10-30T12:00:00+09:00|${body.join("|")}|0123456789abcdef`,
        time: "2026-10-30T12:00:00+09:00",
      },
      { line: `[12:00:00.000] PartyList 0B:${body.join(":")}`, time: "[12:00:00.000]" },
    ] as const;
  },
  memberNumbers = uniqueArray(integer({ min: 1, max: 0xffffffff }), { maxLength: 24 });

describe("party records", () => {
  it("retains alliance IDs separately from the reported party count in the session", () => {
    const members = Array.from({ length: 24 }, (_, index) =>
        (0x10000001 + index).toString(16).toUpperCase(),
      ),
      [{ line }] = partyLines(["ab", ...members.slice(1)], 8);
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
      members: ["000000AB", ...members.slice(1)],
    });
  });

  it("normalizes unique member IDs without confusing party count with alliance size in either wire form", () => {
    assert(
      property(memberNumbers, integer({ min: 0, max: 24 }), (numbers, reported) => {
        const members = numbers.map((value) => value.toString(16)),
          partyCount = Math.min(reported, members.length);
        for (const { line, time } of partyLines(members, partyCount)) {
          expect(parseLine(line)).toStrictEqual({
            kind: "event",
            event: {
              kind: "party",
              partyCount,
              members: members.map((id) => id.toUpperCase()),
              time,
            },
          });
        }
      }),
      {
        numRuns: 100,
        examples: [
          [[], 0],
          [[0x10ff0001, 0x10ff0002], 2],
          [Array.from({ length: 24 }, (_, index) => 0x10000001 + index), 8],
        ],
      },
    );
  });

  it("rejects truncated member lists and case-insensitive duplicates in either wire form", () => {
    assert(
      property(
        uniqueArray(integer({ min: 1, max: 0xffffffff }), { minLength: 1, maxLength: 24 }),
        (numbers) => {
          const members = numbers.map((value) => value.toString(16)),
            truncated = members.slice(0, -1),
            duplicated = [...members, ...members.slice(0, 1).map((id) => id.toUpperCase())];
          for (const { line } of partyLines(truncated, members.length)) {
            expect(parseLine(line)).toEqual({ kind: "invalid" });
          }
          for (const { line } of partyLines(duplicated, members.length)) {
            expect(parseLine(line)).toEqual({ kind: "invalid" });
          }
        },
      ),
      { numRuns: 100, examples: [[[0x10ff0001]]] },
    );
  });

  it.each(partyLines(["ab", "000000AB"], 2))(
    "rejects duplicate actor IDs with different padding",
    ({ line }) => {
      expect(parseLine(line)).toEqual({ kind: "invalid" });
    },
  );

  it("rejects more than 24 alliance members and an invalid network checksum", () => {
    const members = Array.from({ length: 25 }, (_, index) => (0x10000001 + index).toString(16));
    for (const { line } of partyLines(members, 8)) {
      expect(parseLine(line)).toEqual({ kind: "invalid" });
    }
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

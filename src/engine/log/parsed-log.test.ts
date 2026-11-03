import { describe, expect, it, vi } from "vite-plus/test";

import { parseLine } from "./parsed-log";

vi.setConfig({ testTimeout: 5000 });

describe("ACT parsed log input", () => {
  it("extracts zone and cast events without inventing a date", () => {
    expect(parseLine("[14:13:17.993] Territory 01:326:Kugane Ohashi")).toStrictEqual({
      event: { kind: "zone", name: "Kugane Ohashi", time: "[14:13:17.993]", zoneId: "326" },
      kind: "event",
    });
    expect(
      parseLine(
        "[12:47:23.174] StartsCasting 14:40024FC4:The Manipulator:F63:Carnage:40024FC4:The Manipulator:4.70:-0.01531982:-13.86256:10.59466:-4.792213E-05",
      ),
    ).toStrictEqual({
      event: {
        ability: "Carnage",
        abilityId: "F63",
        castTimeMs: 4700,
        kind: "StartsUsing",
        source: "The Manipulator",
        sourceId: "40024FC4",
        target: "The Manipulator",
        targetId: "40024FC4",
        time: "[12:47:23.174]",
      },
      kind: "event",
    });
  });

  it("preserves colon-bearing ability names and an empty target name", () => {
    const result = parseLine(
      "[12:48:36.131] StartsCasting 14:40024FCE:Boss:13D0:Fire: Ice:E0000000::2.70:8:-17:10:0",
    );
    expect(result.kind).toBe("event");
    if (result.kind !== "event" || result.event.kind !== "StartsUsing") {
      throw new Error("Expected cast event");
    }
    expect(result.event.ability).toBe("Fire: Ice");
    expect(result.event.target).toBe("");
  });

  it("preserves colons in zone names", () => {
    expect(
      parseLine("[14:13:17.993] Territory 01:326:The Minstrel's Ballad: Example"),
    ).toStrictEqual({
      event: {
        kind: "zone",
        name: "The Minstrel's Ballad: Example",
        time: "[14:13:17.993]",
        zoneId: "326",
      },
      kind: "event",
    });
  });

  it("distinguishes unrelated rows from malformed supported rows", () => {
    expect(parseLine("[12:00:00.000] ChatLog 00:hello")).toStrictEqual({ kind: "invalid" });
    expect(parseLine("[12:00:00.000] ChatLog 00: StartsCasting 14:missing")).toStrictEqual({
      kind: "invalid",
    });
    expect(parseLine("[25:00:00.000] Territory 01:326:Kugane")).toStrictEqual({ kind: "invalid" });
    expect(parseLine("[12:00:00.000] StartsCasting 14:missing")).toStrictEqual({ kind: "invalid" });
    expect(
      parseLine("[12:00:00.000] StartsCasting 14:A:Boss:B:Attack:C::Infinity:0:0:0:0"),
    ).toStrictEqual({ kind: "invalid" });
  });
});

describe("ACT network log input", () => {
  it.each([
    ["0", 0],
    ["0.125", 125],
    ["3.001", 3001],
  ])("normalizes %s seconds to milliseconds in both wire forms", (seconds, expected) => {
    const lines = [
      `20|2026-10-30T12:00:01+09:00|40000001|Boss|ABCD|Attack|E0000000||${seconds}|0|0|0|0|0123456789abcdef`,
      `[12:00:01.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::${seconds}:0:0:0:0`,
    ];
    for (const line of lines) {
      const result = parseLine(line);
      expect(result).toMatchObject({
        event: { castTimeMs: expected, kind: "StartsUsing" },
        kind: "event",
      });
      if (result.kind !== "event") {
        throw new Error("Expected a parsed cast");
      }
      expect(result.event).not.toHaveProperty("castSeconds");
    }
  });

  it("rejects a finite seconds value that overflows after conversion to milliseconds", () => {
    const seconds = `1${"0".repeat(307)}`;
    expect(
      parseLine(
        `20|2026-10-30T12:00:01+09:00|40000001|Boss|ABCD|Attack|E0000000||${seconds}|0|0|0|0|0123456789abcdef`,
      ),
    ).toEqual({ kind: "invalid" });
    expect(
      parseLine(
        `[12:00:01.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::${seconds}:0:0:0:0`,
      ),
    ).toEqual({ kind: "invalid" });
  });

  it("extracts zone and cast events with their original timestamps", () => {
    expect(
      parseLine("01|2026-10-30T12:00:00.1234567+09:00|326|Example|0123456789abcdef"),
    ).toStrictEqual({
      event: {
        kind: "zone",
        name: "Example",
        time: "2026-10-30T12:00:00.1234567+09:00",
        zoneId: "326",
      },
      kind: "event",
    });
    expect(
      parseLine(
        "20|2026-10-30T12:00:01.1234567+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef",
      ),
    ).toStrictEqual({
      event: {
        ability: "Attack",
        abilityId: "ABCD",
        castTimeMs: 1500,
        kind: "StartsUsing",
        source: "Boss",
        sourceId: "40000001",
        target: "",
        targetId: "E0000000",
        time: "2026-10-30T12:00:01.1234567+09:00",
      },
      kind: "event",
    });
  });

  it("rejects malformed supported network rows and ignores other types", () => {
    expect(parseLine("01|invalid|326|Example|0123456789abcdef")).toStrictEqual({ kind: "invalid" });
    expect(parseLine("20|2026-10-30T12:00:01.0000000+09:00|missing")).toStrictEqual({
      kind: "invalid",
    });
    expect(
      parseLine(
        "20|2026-10-30T12:00:01.0000000+09:00|40000001|Boss|ABCD|Attack|E0000000||Infinity|0|0|0|0|0123456789abcdef",
      ),
    ).toStrictEqual({ kind: "invalid" });
    expect(
      parseLine("01|2026-10-30T12:00:00.1234567+09:00|326|Example|0123456789abcdef0123456789abcdef")
        .kind,
    ).toBe("event");
    expect(parseLine("21|anything")).toStrictEqual({ kind: "invalid" });
    expect(parseLine("99|anything")).toStrictEqual({ kind: "ignored" });
  });
});

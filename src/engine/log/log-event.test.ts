import { parseLine } from "$project/tests/helpers/parsed-log";
import { describe, expect, expectTypeOf, it, vi } from "vite-plus/test";

import { logEvent } from "./log-event";
import type { LogEvent } from "./log-event";

vi.setConfig({ testTimeout: 5000 });

type ParsedEvent = Extract<ReturnType<typeof parseLine>, { kind: "event" }>["event"];

describe("shared parsed-event contract", () => {
  it("uses exactly the schema-derived union for parser results", () => {
    expectTypeOf<ParsedEvent>().toEqualTypeOf<LogEvent>();
  });

  it("preserves network and display cast observations", () => {
    const lines = [
      "20|2026-10-30T12:00:01+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef",
      "[12:00:01.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.50:0:0:0:0",
    ];
    for (const line of lines) {
      const parsed = parseLine(line);
      if (parsed.kind !== "event" || parsed.event.kind !== "StartsUsing") {
        throw new Error("Expected a parsed cast");
      }
      expect(logEvent.schema.parse(parsed.event)).toEqual(parsed.event);
      expect(parsed.event.castTimeMs).toBe(1500);
      expect(parsed.event.target).toBe("");
    }
  });

  it("retains transport-specific timestamp validation", () => {
    expect(parseLine("02|[12:00:01.000]|10000001|Player|0123456789abcdef")).toEqual({
      kind: "invalid",
    });
    expect(parseLine("[25:00:00.000] ChangePrimaryPlayer 02:10000001:Player")).toEqual({
      kind: "invalid",
    });
  });

  it("enforces distinct party identities at the shared schema boundary", () => {
    expect(
      logEvent.party.safeParse({
        kind: "party",
        partyCount: 2,
        members: ["10FF0001", "10ff0001"],
        time: "[12:00:01.000]",
      }).success,
    ).toBe(false);
  });
});

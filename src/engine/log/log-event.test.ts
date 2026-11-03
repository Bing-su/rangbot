import { authoring } from "$src/engine/authoring/trigger-authoring";
import { describe, expect, expectTypeOf, it, vi } from "vite-plus/test";

import { logEvent } from "./log-event";
import type { LogEvent } from "./log-event";
import { parseLine } from "./parsed-log";

vi.setConfig({ testTimeout: 5000 });

type ParsedEvent = Extract<ReturnType<typeof parseLine>, { kind: "event" }>["event"];

describe("shared parsed-event contract", () => {
  it("uses exactly the schema-derived union for parser results", () => {
    expectTypeOf<ParsedEvent>().toEqualTypeOf<LogEvent>();
  });

  it("passes network and display observations directly to typed author callbacks", () => {
    const { rule } = authoring.forEvents<LogEvent>().mechanic(() => ({})),
      cast = rule({
        condition: ({ event }) => event.castTimeMs === 1500 && event.target === "",
        id: "cast-duration",
        on: { abilityId: "ABCD", kind: "StartsUsing" },
      }),
      lines = [
        "20|2026-10-30T12:00:01+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef",
        "[12:00:01.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.50:0:0:0:0",
      ];
    for (const line of lines) {
      const parsed = parseLine(line);
      if (parsed.kind !== "event" || parsed.event.kind !== "StartsUsing") {
        throw new Error("Expected a parsed cast");
      }
      expect(logEvent.schema.parse(parsed.event)).toEqual(parsed.event);
      expect(
        cast.condition?.({
          event: parsed.event,
          identity: { instanceId: "mechanic-1", invocationId: "cast-1", sourceId: "source-1" },
          nowMs: 0,
          state: {},
        }),
      ).toBe(true);
    }
  });

  it("does not allow a matcher to borrow fields from another event family", () => {
    const { rule } = authoring.forEvents<LogEvent>().mechanic(() => ({}));
    const invalid = rule({
      id: "wrong-family",
      // @ts-expect-error A cast does not have head-marker fields.
      on: { kind: "StartsUsing", markerId: "00A9" },
    });
    expect(invalid.id).toBe("wrong-family");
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
        members: ["10FF0001", "10ff0001"],
        time: "[12:00:01.000]",
      }).success,
    ).toBe(false);
  });
});

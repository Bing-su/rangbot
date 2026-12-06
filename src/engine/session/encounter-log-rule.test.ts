import { parseLine } from "$project/tests/helpers/parsed-log";
import { expect, it, vi } from "vite-plus/test";

import { encounterLogRule } from "./encounter-log-rule";

vi.setConfig({ testTimeout: 5000 });

const mapMatcher = (match: Record<string, string>) =>
  encounterLogRule.matcherSchema.parse({ eventKind: "MapEffect", match });

it("matches fixed-width map fields by value and keeps a missing instance distinct from zero", () => {
  const parsed = parseLine("257|2026-11-02T00:00:00.000Z||00020001|0A|0|0|0123456789ABCDEF");
  if (parsed.kind !== "event") {
    throw new Error("Expected a parsed batched map effect");
  }
  expect(
    encounterLogRule.matches(parsed.event, mapMatcher({ flags: "20001", location: "a" })),
  ).toBe(true);
  expect(encounterLogRule.matches(parsed.event, mapMatcher({ instance: "0" }))).toBe(false);
  expect(encounterLogRule.matches(parsed.event, mapMatcher({ instance: "" }))).toBe(true);
  expect(() => mapMatcher({ location: "1FF" })).toThrow("Invalid log match field or value");
});

it("retains the spellings of chat filter codes and text", () => {
  const parsed = parseLine("00|2026-11-02T00:00:00.000Z|0038||02|0123456789ABCDEF");
  if (parsed.kind !== "event") {
    throw new Error("Expected a parsed chat event");
  }
  for (const [code, text, expected] of [
    ["0038", "02", true],
    ["38", "02", false],
    ["0038", "2", false],
  ] as const) {
    const matcher = encounterLogRule.matcherSchema.parse({
      eventKind: "gameLog",
      match: { code, text },
    });
    expect(encounterLogRule.matches(parsed.event, matcher)).toBe(expected);
  }
});

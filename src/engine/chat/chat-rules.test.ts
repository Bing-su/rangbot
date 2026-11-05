import sharedRules from "$project/tests/fixtures/chat-rules.json";
// The test exceeds the host's fixed string limit.
import { describe, expect, it, vi } from "vite-plus/test";

import { chatRules } from "./chat-rules";

vi.setConfig({ testTimeout: 5000 });

const encounter = (
    rules: readonly { code: string; mode?: string; text: string; delayMs?: number }[],
  ) => ({
    timeline: 'timeline 1 "Chat filters" {}',
    zoneId: "86",
    encounterLogRules: rules.map(({ code, mode, text, delayMs }, index) => ({
      id: String(index),
      scope: "encounter",
      on: { eventKind: "gameLog", match: { code, text }, textMode: mode },
      delayMs,
    })),
  }),
  testEncounter = encounter([
    ...chatRules.rulesSchema.parse(sharedRules),
    { code: "0038", mode: "exact", text: "testNetRegexTimeline" },
    { code: "0039", mode: "prefix", text: "전투 시작!" },
    { code: "001D", mode: "suffix", text: "나무인형을 쿡쿡 찌릅니다." },
  ]);

describe("active encounter chat rules", () => {
  it("exports deduplicated literal rules without exposing unrelated chat", () => {
    const rules = chatRules.fromEncounter(testEncounter);
    for (const rule of chatRules.rulesSchema.parse(sharedRules)) {
      expect(rules).toContainEqual(rule);
    }
    expect(rules).toContainEqual({ code: "0038", mode: "exact", text: "testNetRegexTimeline" });
    expect(rules).toContainEqual({ code: "0039", mode: "prefix", text: "전투 시작!" });
    expect(rules).toContainEqual({
      code: "001D",
      mode: "suffix",
      text: "나무인형을 쿡쿡 찌릅니다.",
    });
    expect(new Set(rules.map((rule) => JSON.stringify(rule))).size).toBe(rules.length);
    expect(rules).not.toContainEqual({ code: "0038", mode: "suffix", text: "" });
  });

  it("rejects input rules that exceed host limits", () => {
    expect(() =>
      chatRules.fromEncounter(encounter([{ code: "001D", text: "x".repeat(257) }])),
    ).toThrow("Too big: expected string to have <=256 characters");
  });

  it("keeps first-seen filter order while distinguishing modes and ignoring trigger timing", () => {
    const rules = chatRules.fromEncounter(
      encounter([
        { code: "0038", delayMs: 1000, mode: "exact", text: "ready" },
        { code: "0038", delayMs: 0, mode: "prefix", text: "ready" },
        { code: "0038", delayMs: 2000, mode: "exact", text: "ready" },
        { code: "0038", delayMs: 0, mode: "exact", text: "go" },
      ]),
    );
    expect(rules).toEqual([
      { code: "0038", mode: "exact", text: "ready" },
      { code: "0038", mode: "prefix", text: "ready" },
      { code: "0038", mode: "exact", text: "go" },
    ]);
  });

  it("deduplicates rules across encounters and enforces the combined limit", () => {
    expect(chatRules.fromEncounters([testEncounter, testEncounter])).toEqual(
      chatRules.fromEncounter(testEncounter),
    );
    // The combined filter must fit the host's limit.
    const many = Array.from({ length: 257 }, (_value, index) => ({
      code: "0038",
      delayMs: 0,
      text: `test-${index}`,
    }));
    expect(() => chatRules.fromEncounters([encounter(many)])).toThrow(
      "Too big: expected array to have <=256 items",
    );
  });
});

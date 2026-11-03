import sharedRules from "$project/tests/fixtures/chat-rules.json";
// The test exceeds the host's fixed string limit.
import { describe, expect, it, vi } from "vite-plus/test";

import { chatRules } from "./chat-rules";

vi.setConfig({ testTimeout: 5000 });

const testEncounter = {
  entries: [],
  zoneId: "86",
  chatSync: [
    ...chatRules.rulesSchema.parse(sharedRules).map((rule) => Object.assign({ offsetMs: 0 }, rule)),
    { code: "0038", mode: "exact", text: "testNetRegexTimeline", offsetMs: 0 },
    { code: "0039", mode: "prefix", text: "전투 시작!", offsetMs: 0 },
    { code: "001D", mode: "suffix", text: "나무인형을 쿡쿡 찌릅니다.", offsetMs: 0 },
  ],
};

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
      chatRules.fromEncounter({
        chatTriggers: [{ code: "001D", delayMs: 0, messageKey: "x", text: "x".repeat(257) }],
        entries: [],
        zoneId: "86",
      }),
    ).toThrow("Too big: expected string to have <=256 characters");
  });

  it("keeps first-seen filter order while distinguishing modes and ignoring trigger timing", () => {
    const rules = chatRules.fromEncounter({
      chatTriggers: [
        { code: "0038", delayMs: 1000, messageKey: "first", mode: "exact", text: "ready" },
        { code: "0038", delayMs: 0, messageKey: "prefix", mode: "prefix", text: "ready" },
        { code: "0038", delayMs: 2000, messageKey: "duplicate", mode: "exact", text: "ready" },
        { code: "0038", delayMs: 0, messageKey: "last", mode: "exact", text: "go" },
      ],
      entries: [],
      zoneId: "86",
    });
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
      messageKey: "alert",
      text: `test-${index}`,
    }));
    expect(() =>
      chatRules.fromEncounters([{ chatTriggers: many, entries: [], zoneId: "86" }]),
    ).toThrow("Too big: expected array to have <=256 items");
  });
});

import sharedRules from "$project/tests/fixtures/chat-rules.json";
import { session } from "$src/engine/session/session";
import { array, assert, constantFrom, integer, property, record } from "fast-check";
// The test exceeds the host's fixed string limit.
import { describe, expect, it, vi } from "vite-plus/test";

import { chatRules } from "./chat-rules";

vi.setConfig({ testTimeout: 5000 });

const encounter = (
    rules: readonly { code: string; mode?: string; text: string; delayMs?: number }[],
  ) => ({
    timeline: 'timeline 2 "Chat filters" {}',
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
    { code: "0038", mode: "exact", text: "rangbot start" },
    { code: "0039", mode: "prefix", text: "전투 시작!" },
    { code: "001D", mode: "suffix", text: "나무인형을 쿡쿡 찌릅니다." },
  ]);

describe("active encounter chat rules", () => {
  it("keeps filter order for timelines, triggers, cancellation and reset signals", () => {
    const [trigger] = encounter([{ code: "0038", text: "trigger" }]).encounterLogRules;
    const definition = {
      zoneId: "86",
      resetOn: [{ eventKind: "gameLog", match: { code: "0038", text: "reset" } }],
      encounterLogRules: [
        {
          ...trigger,
          task: {
            cancelOn: {
              on: { eventKind: "gameLog", match: { code: "0038", text: "cancel" } },
              matches: () => true,
            },
          },
        },
      ],
    };
    const timeline = 'timeline 2 "Chat" { start GameLog code="0038" line="start"; }';
    expect(chatRules.fromEncounters([{ ...definition, timeline }]).map(({ text }) => text)).toEqual(
      ["start", "trigger", "cancel", "reset"],
    );
    expect(chatRules.fromEncounters([definition]).map(({ text }) => text)).toEqual([
      "reset",
      "trigger",
      "cancel",
    ]);
  });

  it("derives the same bounded subscriptions from already prepared sessions", () => {
    expect(chatRules.fromSessions([session.create(testEncounter)])).toEqual(
      chatRules.fromEncounters([testEncounter]),
    );
  });

  it("exports deduplicated literal rules without exposing unrelated chat", () => {
    expect(chatRules.fromEncounters([testEncounter])).toEqual([
      ...sharedRules,
      { code: "0039", mode: "prefix", text: "전투 시작!" },
    ]);
  });

  it("rejects input rules that exceed host limits", () => {
    expect(() =>
      chatRules.fromEncounters([encounter([{ code: "001D", text: "x".repeat(257) }])]),
    ).toThrow("Too big: expected string to have <=256 characters");
  });

  it("keeps first-seen filter order while distinguishing modes and ignoring trigger timing", () => {
    const rule = record({
        code: constantFrom("0038", "0039", "001d", "001D"),
        mode: constantFrom("exact", "prefix", "suffix"),
        text: constantFrom("ready", "go", "전투 시작!"),
        delayMs: integer({ min: 0, max: 2000 }),
      }),
      groups = array(array(rule, { maxLength: 8 }), { maxLength: 4 });
    assert(
      property(groups, (inputs) => {
        const original = structuredClone(inputs),
          normalized = inputs
            .flat()
            .map(({ code, mode, text }) => ({ code: code.toUpperCase(), mode, text }));
        const expected: ReturnType<typeof chatRules.fromEncounters> = [],
          definitions: ReturnType<typeof encounter>[] = [];
        for (const current of normalized) {
          const duplicate = expected.some(
            (candidate) =>
              candidate.code === current.code &&
              candidate.mode === current.mode &&
              candidate.text === current.text,
          );
          if (!duplicate) {
            expected.push(current);
          }
        }
        for (const rules of inputs) {
          const duplicates = rules.map((current) => ({ ...current, delayMs: current.delayMs + 1 }));
          definitions.push(encounter(rules.concat(duplicates)));
        }
        expect(chatRules.fromEncounters(definitions)).toEqual(expected);
        expect(chatRules.fromEncounters(definitions.concat(definitions))).toEqual(expected);
        expect(inputs).toEqual(original);
      }),
      {
        numRuns: 50,
        examples: [
          [[]],
          [
            [
              [
                { code: "0038", delayMs: 1000, mode: "exact", text: "ready" },
                { code: "0038", delayMs: 0, mode: "prefix", text: "ready" },
                { code: "0038", delayMs: 2000, mode: "exact", text: "ready" },
                { code: "0038", delayMs: 0, mode: "exact", text: "go" },
              ],
            ],
          ],
        ],
      },
    );
  });

  it("enforces the combined limit after merging individually valid encounter filters", () => {
    // The combined filter must fit the host's limit.
    const many = Array.from({ length: 257 }, (_value, index) => ({
      code: "0038",
      delayMs: 0,
      text: `test-${index}`,
    }));
    expect(
      chatRules.fromEncounters([encounter(many.slice(0, 128)), encounter(many.slice(128, 256))]),
    ).toHaveLength(256);
    expect(() =>
      chatRules.fromEncounters([encounter(many.slice(0, 128)), encounter(many.slice(128))]),
    ).toThrow("Too big: expected array to have <=256 items");
  });
});

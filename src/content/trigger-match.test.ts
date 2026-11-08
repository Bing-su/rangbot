import { assert, constantFrom, integer, property, string, uniqueArray } from "fast-check";
import { expect, it, vi } from "vite-plus/test";

import { triggerMatch } from "./trigger-match";

vi.setConfig({ testTimeout: 5000 });

it("normalizes event fields and intersects phase selectors without changing authored input", () => {
  const ids = uniqueArray(integer({ min: 0, max: 255 }), { maxLength: 7 }),
    phases = uniqueArray(integer({ min: 0, max: 3 }), { maxLength: 3 });
  assert(
    property(ids, ids, phases, phases, (commonIds, specificIds, commonPhases, specificPhases) => {
      // Shared anchors guarantee a valid intersection; frozen arrays protect authored selectors.
      const leftIds = [...new Set(commonIds.concat(0xab))],
        rightIds = [...new Set(specificIds.concat(0xab))],
        leftPhases = [...new Set(commonPhases.concat(2))],
        rightPhases = [...new Set(specificPhases.concat(2))],
        common = Object.freeze({
          abilityId: Object.freeze(leftIds.map((id) => id.toString(16).padStart(4, "0"))),
          phase: Object.freeze(leftPhases.map((id) => `phase-${id}`)),
        }),
        specific = Object.freeze({
          abilityId: Object.freeze(
            rightIds.map((id) => id.toString(16).toUpperCase().padStart(4, "0")),
          ),
          phase: Object.freeze(rightPhases.map((id) => `phase-${id}`)),
        }),
        sharedIds = leftIds.filter((id) => rightIds.includes(id)),
        sharedPhases = leftPhases.filter((id) => rightPhases.includes(id)),
        combine = () =>
          triggerMatch.combine(common, specific, { eventKind: "StartsUsing", id: "example" });
      expect(combine()).toEqual({
        abilityId: sharedIds.map((id) => id.toString(16).toUpperCase().padStart(4, "0")),
        phase: sharedPhases.map((id) => `phase-${id}`),
      });
    }),
    {
      numRuns: 100,
      examples: [
        [[0xab, 0xcd], [0xab], [1, 2], [2]],
        [[], [], [], []],
      ],
    },
  );
});

it("rejects disjoint ability or phase selectors instead of weakening either constraint", () => {
  const selectors = uniqueArray(integer({ min: 0, max: 127 }), { minLength: 1, maxLength: 4 });
  assert(
    property(constantFrom("abilityId", "phase"), selectors, selectors, (field, left, right) => {
      const common = {
          abilityId: ["00AB"],
          phase: ["shared"],
          [field]: left.map((id) =>
            field === "abilityId" ? id.toString(16).padStart(4, "0") : `left-${id}`,
          ),
        },
        specific = {
          abilityId: ["00AB"],
          phase: ["shared"],
          [field]: right.map((id) =>
            field === "abilityId" ? (id + 128).toString(16).padStart(4, "0") : `right-${id}`,
          ),
        };
      expect(() =>
        triggerMatch.combine(common, specific, { eventKind: "StartsUsing", id: "example" }),
      ).toThrow(`Disjoint match field ${field} in trigger example`);
    }),
    {
      numRuns: 100,
      examples: [
        ["abilityId", [1], [1]],
        ["phase", [1], [1]],
      ],
    },
  );
});

it.each(["prefix", "suffix"] as const)(
  "keeps the stronger %s constraint in either authoring order and rejects disjoint text",
  (mode) => {
    assert(
      property(
        string({ minLength: 1, maxLength: 16 }),
        string({ maxLength: 16 }),
        (text, extra) => {
          const stronger = mode === "prefix" ? text + extra : extra + text,
            common = { code: "00ab", text },
            specific = { code: "00AB", text: stronger },
            options = { eventKind: "gameLog", id: "chat", textMode: mode },
            left = mode === "prefix" ? `a${text}` : `${text}a`,
            right = mode === "prefix" ? `b${text}` : `${text}b`;
          expect(triggerMatch.combine(common, specific, options)).toEqual({
            code: ["00ab"],
            text: [stronger],
          });
          expect(triggerMatch.combine(specific, common, options)).toEqual({
            code: ["00AB"],
            text: [stronger],
          });
          expect(() => triggerMatch.combine({ text: left }, { text: right }, options)).toThrow(
            "Disjoint match field text",
          );
        },
      ),
      {
        numRuns: 100,
        examples: [
          ["rangbot", " start"],
          ["start", "rangbot "],
          ["A.B", ""],
        ],
      },
    );
  },
);

it("keeps translated pattern groups and escaped literal names as independent constraints", () => {
  expect(
    triggerMatch.combine(
      { source: { patterns: [["Boss.*", "Enemy.*"]] } },
      { source: "A.B" },
      {
        eventKind: "StartsUsing",
        id: "translated",
      },
    ),
  ).toEqual({ source: { patterns: [["Boss.*", "Enemy.*"], ["A\\.B"]] } });
});

it("reports disjoint selectors and validates unsupported fields before intersection", () => {
  expect(() =>
    triggerMatch.combine(
      { phase: "first" },
      { phase: "second" },
      {
        eventKind: "StartsUsing",
        id: "phase-rule",
      },
    ),
  ).toThrow("Disjoint match field phase in trigger phase-rule");
  expect(() =>
    triggerMatch.combine(
      { unsupported: "value" },
      {},
      {
        eventKind: "StartsUsing",
        id: "invalid-rule",
      },
    ),
  ).toThrow("Invalid log match field or value");
});

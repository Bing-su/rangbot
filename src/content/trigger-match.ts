import type { ChatTextMode } from "$src/engine/chat/chat-rule-schema";
import { type PatternGroups, encounterLogRule } from "$src/engine/session/encounter-log-rule";
import { translationRules } from "$src/engine/translation-rules";
import { z } from "zod";

type Match = Readonly<Record<string, unknown>>;
interface Options {
  eventKind: string;
  id: string;
  textMode?: ChatTextMode | undefined;
}
const alternatives = (value: unknown): readonly unknown[] =>
  Array.isArray(value) ? value : [value];

const normalizeMatch = (input: Match, eventKind: string, textMode?: ChatTextMode): Match => {
  const { phase, ...fields } = input,
    { match } = encounterLogRule.matcherSchema.parse({ eventKind, match: fields, textMode });
  return phase === undefined ? match : { ...match, phase };
};

// Only validated event fields reach this check; phase selectors stay outside name patterns.
const isPatternGroup = (value: unknown): value is PatternGroups =>
  typeof value === "object" && value !== null && !Array.isArray(value);

const intersect = (
  left: unknown,
  right: unknown,
  ignoreCase: boolean,
  mode: ChatTextMode | undefined,
) => {
  if (typeof left === "string" && typeof right === "string") {
    if (ignoreCase) {
      return left.toUpperCase() === right.toUpperCase() ? [left] : [];
    }
    if (mode === "prefix") {
      if (left.startsWith(right)) {
        return [left];
      }
      return right.startsWith(left) ? [right] : [];
    }
    if (mode === "suffix") {
      if (left.endsWith(right)) {
        return [left];
      }
      return right.endsWith(left) ? [right] : [];
    }
  }
  return left === right ? [left] : [];
};

const combineMatch = (common: Match, specific: Match, id: string, chatMode?: ChatTextMode) => {
  const result = { ...common, ...specific };
  for (const [field, value] of Object.entries(common)) {
    if (!Object.hasOwn(specific, field)) {
      continue;
    }
    const other = specific[field];
    if (field !== "phase" && (isPatternGroup(value) || isPatternGroup(other))) {
      const literals = (input: unknown) => [
        z.array(z.string()).parse(alternatives(input)).map(translationRules.escape),
      ];
      result[field] = {
        patterns: [
          ...(isPatternGroup(value) ? value.patterns : literals(value)),
          ...(isPatternGroup(other) ? other.patterns : literals(other)),
        ],
      };
      continue;
    }
    const allowed = alternatives(other),
      intersection = alternatives(value).flatMap((left) =>
        allowed.flatMap((right) =>
          intersect(
            left,
            right,
            field === "code" && chatMode !== undefined,
            field === "text" ? chatMode : undefined,
          ),
        ),
      );
    if (intersection.length === 0) {
      throw new Error(`Disjoint match field ${field} in trigger ${id}`);
    }
    result[field] = intersection;
  }
  return result;
};
// Validate both authored filters before combining them; phase selection remains separate from event fields.
const combine = (common: Match, specific: Match, { eventKind, id, textMode }: Options): Match =>
  combineMatch(
    normalizeMatch(common, eventKind, textMode),
    normalizeMatch(specific, eventKind, textMode),
    id,
    textMode,
  );
const triggerMatch = { combine };
export { triggerMatch };
export type { Match };

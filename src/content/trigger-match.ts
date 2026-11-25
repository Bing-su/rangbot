import type { ChatTextMode } from "$src/engine/chat/chat-rule-schema";
import { type PatternGroups, encounterLogRule } from "$src/engine/session/encounter-log-rule";
import { translationRules } from "$src/engine/translation-rules";
import { z } from "zod";

type MatchScalar = string | number | boolean | null;
type MatchOptions = {
  readonly logText?: string;
  readonly mode?: string;
  readonly value?: string | readonly string[];
  readonly patterns?: readonly (readonly string[])[];
};
type MatchChoice = MatchScalar | MatchOptions;
type MatchField = MatchChoice | readonly MatchChoice[];
type Match = Readonly<Record<string, MatchField | undefined>>;
interface Options {
  eventKind: string;
  id: string;
  textMode?: ChatTextMode | undefined;
}
const alternatives = (value: MatchField | undefined) => [value].flat();

const normalizeMatch = (input: Match, eventKind: string, textMode?: ChatTextMode): Match => {
  const { phase, ...fields } = input,
    { match } = encounterLogRule.matcherSchema.parse({ eventKind, match: fields, textMode });
  return phase === undefined ? match : { ...match, phase };
};

// Only validated event fields reach this check; phase selectors stay outside name patterns.
const isPatternGroup = (value: MatchField | undefined): value is PatternGroups =>
  value instanceof Object && "patterns" in value;

const intersect = (
  left: MatchChoice | undefined,
  right: MatchChoice | undefined,
  ignoreCase: boolean,
  mode: ChatTextMode | undefined,
) => {
  const first = z.string().safeParse(left).data,
    second = z.string().safeParse(right).data;
  if (first !== undefined && second !== undefined) {
    if (ignoreCase) {
      return first.toUpperCase() === second.toUpperCase() ? [first] : [];
    }
    if (mode === "prefix") {
      if (first.startsWith(second)) {
        return [first];
      }
      return second.startsWith(first) ? [second] : [];
    }
    if (mode === "suffix") {
      if (first.endsWith(second)) {
        return [first];
      }
      return second.endsWith(first) ? [second] : [];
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
      const literals = (input: MatchField | undefined) => [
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
      intersection = alternatives(value)
        .flatMap((left) =>
          allowed.flatMap((right) =>
            intersect(
              left,
              right,
              field === "code" && chatMode !== undefined,
              field === "text" ? chatMode : undefined,
            ),
          ),
        )
        .filter((item) => item !== undefined);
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

import type { Event, Match, Rule } from "$project/tests/reference/mechanic-contract";
import { z } from "zod";

const actorIdSchema = z
  .string()
  .min(1)
  .refine(
    (value) => !Object.hasOwn(Object.prototype, value),
    "Actor IDs must not shadow Object.prototype",
  );

const isClauses = (match: Rule<unknown>["on"]): match is readonly [Match, ...Match[]] =>
    Array.isArray(match),
  matches = (event: Event, match: Rule<unknown>["on"]): boolean => {
    if (isClauses(match)) {
      return match.some((clause) => matches(event, clause));
    }
    return Object.entries(match).every(([field, expected]) => {
      const actual = Object.entries(event).find(([key]) => key === field)?.[1];
      return Array.isArray(expected) ? expected.includes(actual) : actual === expected;
    });
  };

export { actorIdSchema, isClauses, matches };
export { assignments } from "$src/content/pilots/complex/assignments";

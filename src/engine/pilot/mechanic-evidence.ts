import type { Event, Match, Rule } from "$src/engine/pilot/mechanic-contract";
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

const assignments = (
  players: readonly string[],
  rows: readonly Readonly<{ player: string; slot: string }>[],
  capacity: Readonly<Record<string, number>>,
): readonly string[] => {
  const errors: string[] = [];
  for (const player of players) {
    const count = rows.filter((row) => row.player === player).length;
    if (count !== 1) {
      errors.push(`${player}: expected one assignment, got ${count}`);
    }
  }
  for (const row of rows) {
    if (!players.includes(row.player)) {
      errors.push(`${row.player}: outside roster`);
    }
    if (capacity[row.slot] === undefined) {
      errors.push(`${row.slot}: unknown slot`);
    }
  }
  for (const [slot, limit] of Object.entries(capacity)) {
    if (rows.filter((row) => row.slot === slot).length !== limit) {
      errors.push(`${slot}: expected ${limit} occupants`);
    }
  }
  return errors;
};

export { actorIdSchema, assignments, isClauses, matches };

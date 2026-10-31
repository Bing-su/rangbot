import { z } from "zod";

interface Timeline {
  readonly entries: readonly {
    readonly id: string;
    readonly offsetMs: number;
    readonly durationMs?: number | undefined;
    readonly hidden?: boolean | undefined;
    readonly requiresPlayer?: boolean | undefined;
    readonly roles?: readonly ("tank" | "healer" | "dps")[] | undefined;
  }[];
  readonly originMs: number | undefined;
}

interface TimelineRow {
  readonly active?: true | undefined;
  readonly id: string;
  readonly progress?: number | undefined;
  readonly remainingMs: number;
  readonly requiresPlayer?: true | undefined;
}

/* oxlint-disable no-magic-numbers -- Zero marks the due-time boundary and the start of the result slice. */
const milliseconds = z.number().int().nonnegative(),
  entrySchema = z.strictObject({
    durationMs: milliseconds.positive().optional(),
    hidden: z.boolean().optional(),
    id: z.string().nonempty(),
    offsetMs: milliseconds,
    requiresPlayer: z.boolean().optional(),
    roles: z
      .array(z.enum(["tank", "healer", "dps"]))
      .nonempty()
      .optional(),
  }),
  entriesSchema = z.array(entrySchema),
  limitSchema = z.number().int().nonnegative(),
  create = (input: unknown): Timeline => ({
    entries: entriesSchema.parse(input),
    originMs: undefined,
  }),
  synchronize = (
    timeline: ReturnType<typeof create>,
    anchorOffsetMs: number,
    elapsedMs: number,
  ) => ({
    ...timeline,
    originMs: milliseconds.parse(elapsedMs) - milliseconds.parse(anchorOffsetMs),
  }),
  reset = (timeline: Timeline): Timeline => ({ ...timeline, originMs: undefined }),
  upcoming = (
    timeline: ReturnType<typeof create>,
    elapsedMs: number,
    limit: number,
  ): TimelineRow[] => {
    const now = milliseconds.parse(elapsedMs),
      count = limitSchema.parse(limit),
      origin = timeline.originMs;
    if (origin === undefined) {
      return [];
    }
    return (
      timeline.entries
        .filter((entry) => entry.hidden !== true)
        // Active and upcoming rows have different clock calculations.
        // oxlint-disable-next-line max-statements
        .map((entry) => {
          const remainingMs = entry.offsetMs - now + origin;
          if (!Number.isSafeInteger(remainingMs)) {
            throw new RangeError("Timeline time is outside the safe integer range");
          }
          if (entry.durationMs !== undefined && remainingMs <= 0) {
            const activeRemainingMs = remainingMs + entry.durationMs;
            if (!Number.isSafeInteger(activeRemainingMs)) {
              throw new RangeError("Timeline time is outside the safe integer range");
            }
            // Construct the active row after checking its end time.
            // oxlint-disable-next-line one-var
            const active = {
              active: true as const,
              id: entry.id,
              progress: 1 - activeRemainingMs / entry.durationMs,
              remainingMs: activeRemainingMs,
            };
            if (entry.requiresPlayer === true) {
              return Object.assign(active, { requiresPlayer: true as const });
            }
            return active;
          }
          if (entry.requiresPlayer === true) {
            return { id: entry.id, remainingMs, requiresPlayer: true as const };
          }
          return { id: entry.id, remainingMs };
        })
        .filter((entry) => entry.remainingMs >= 0)
        // Sorting is safe because the mapped array is newly allocated.
        // oxlint-disable-next-line unicorn/no-array-sort
        .sort((left, right) => left.remainingMs - right.remainingMs)
        .slice(0, count)
    );
  },
  timeline = { create, reset, synchronize, upcoming };

export default timeline;

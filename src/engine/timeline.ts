import { z } from "zod";

interface Timeline {
  readonly entries: readonly { readonly id: string; readonly offsetMs: number }[];
  readonly originMs: number | undefined;
}

/* oxlint-disable no-magic-numbers -- Zero marks the due-time boundary and the start of the result slice. */
const milliseconds = z.number().int().nonnegative(),
  entrySchema = z.strictObject({
    id: z.string().nonempty(),
    offsetMs: milliseconds,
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
  upcoming = (timeline: ReturnType<typeof create>, elapsedMs: number, limit: number) => {
    const now = milliseconds.parse(elapsedMs),
      count = limitSchema.parse(limit),
      origin = timeline.originMs;
    if (origin === undefined) {
      return [];
    }
    return (
      timeline.entries
        .map((entry) => {
          const remainingMs = entry.offsetMs - now + origin;
          if (!Number.isSafeInteger(remainingMs)) {
            throw new RangeError("Timeline time is outside the safe integer range");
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

import { z } from "zod";

const milliseconds = z.number().int().nonnegative(),
  actorId = z
    .string()
    .regex(/^[0-9a-f]{1,8}$/i)
    .transform((value) => value.toUpperCase().padStart(8, "0")),
  requestId = z.string().min(1).max(128),
  timing = {
    maxAgeMs: milliseconds,
    timeoutMs: milliseconds.min(1000).max(10_000),
  },
  request = z.union([
    z.strictObject({
      ...timing,
      actorIds: z
        .array(actorId)
        .min(1)
        .max(24)
        .refine((ids) => new Set(ids).size === ids.length)
        .readonly(),
    }),
    z.strictObject({ ...timing, targetName: z.string().min(1).max(128) }),
  ]),
  sample = z.strictObject({
    actorId,
    health: z
      .strictObject({
        current: z.number().int().nonnegative(),
        maximum: z.number().int().positive(),
      })
      .refine(({ current, maximum }) => current <= maximum)
      .optional(),
    sampledAtMs: milliseconds,
    x: z.number().finite(),
    y: z.number().finite(),
  }),
  distance = z.strictObject({
    kind: z.literal("distance"),
    distance: z.number().finite().nonnegative(),
    sampledAtMs: milliseconds,
  }),
  result = z.discriminatedUnion("kind", [
    z.strictObject({ kind: z.literal("positions"), positions: z.array(sample).max(24) }),
    distance,
    z.strictObject({ kind: z.literal("unavailable") }),
  ]),
  reply = { requestId, result },
  positionQuery = { reply, request };

type PositionRequest = z.output<typeof request>;
type PositionOutcome =
  | Readonly<{ kind: "positions"; positions: readonly Readonly<z.output<typeof sample>>[] }>
  | Readonly<z.output<typeof distance>>
  | Readonly<{ kind: "unavailable" | "timeout" | "stale" }>;

export { positionQuery };
export type { PositionOutcome, PositionRequest };

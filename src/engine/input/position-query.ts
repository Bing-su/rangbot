import { z } from "zod";

const milliseconds = z.number().int().nonnegative(),
  actorId = z
    .string()
    .regex(/^[0-9a-f]{1,8}$/i)
    .transform((value) => value.toUpperCase().padStart(8, "0")),
  requestId = z.string().min(1).max(128),
  request = z.strictObject({
    actorIds: z
      .array(actorId)
      .min(1)
      .max(24)
      .refine((ids) => new Set(ids).size === ids.length)
      .readonly(),
    maxAgeMs: milliseconds,
    timeoutMs: milliseconds.min(1000).max(10_000),
  }),
  sample = z.strictObject({
    actorId,
    sampledAtMs: milliseconds,
    x: z.number().finite(),
    y: z.number().finite(),
  }),
  result = z.discriminatedUnion("kind", [
    z.strictObject({ kind: z.literal("positions"), positions: z.array(sample).max(24) }),
    z.strictObject({ kind: z.literal("unavailable") }),
  ]),
  reply = { requestId, result },
  positionQuery = { reply, request };

type PositionRequest = z.output<typeof request>;
type PositionOutcome =
  | Readonly<{ kind: "positions"; positions: readonly Readonly<z.output<typeof sample>>[] }>
  | Readonly<{ kind: "unavailable" | "timeout" | "stale" }>;

export { positionQuery };
export type { PositionOutcome, PositionRequest };

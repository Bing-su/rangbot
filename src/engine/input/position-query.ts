import { z } from "zod";

// Match the native actor table, not party size; a query can include players and NPCs together.
const maximumActors = 629,
  milliseconds = z.number().int().nonnegative(),
  actorId = z
    .string()
    .regex(/^[0-9a-f]{1,8}$/i)
    .transform((value) => value.toUpperCase().padStart(8, "0")),
  bnpcId = z.number().int().positive().max(4_294_967_295),
  // Opaque wire token: exclude delimiters and JSON escapes, without encoding input order.
  requestId = z
    .string()
    .min(1)
    .max(128)
    .regex(/^[A-Za-z0-9_.:-]+$/),
  timing = {
    maxAgeMs: milliseconds,
    timeoutMs: milliseconds.positive(),
    notBeforeMs: milliseconds.optional(),
  },
  requiredFields = z
    .array(z.enum(["heading", "health"]))
    .transform((fields) => [...new Set(fields)])
    .readonly()
    .optional(),
  request = z.union([
    z.strictObject({
      ...timing,
      required: requiredFields,
      actorIds: z
        .array(actorId)
        .min(1)
        .max(maximumActors)
        .refine((ids) => new Set(ids).size === ids.length)
        .readonly(),
    }),
    z.strictObject({ ...timing, targetName: z.string().min(1).max(128) }),
    z.strictObject({ ...timing, required: requiredFields, bnpcId }),
  ]),
  sample = z.strictObject({
    actorId,
    bnpcId: bnpcId.optional(),
    heading: z.number().finite().optional(),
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
    z.strictObject({ kind: z.literal("positions"), positions: z.array(sample).max(maximumActors) }),
    distance,
    z.strictObject({ kind: z.literal("unavailable") }),
  ]),
  reply = { requestId, result },
  positionQuery = { reply, request };

type PositionRequest = z.output<typeof request>;
type IssuedPositionRequest = Readonly<
  PositionRequest & { requestId: string; issuedSequence: number; expiresAtMs: number }
>;
type PositionOutcome =
  | Readonly<{ kind: "positions"; positions: readonly Readonly<z.output<typeof sample>>[] }>
  | Readonly<z.output<typeof distance>>
  | Readonly<{ kind: "unavailable" | "timeout" | "stale" }>;

export { positionQuery };
export type { IssuedPositionRequest, PositionOutcome, PositionRequest };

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
  requestSchema = z.union([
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
    z: z.number().finite().optional(),
  }),
  distance = z.strictObject({
    kind: z.literal("distance"),
    distance: z.number().finite().nonnegative(),
    sampledAtMs: milliseconds,
  }),
  result = z.discriminatedUnion("kind", [
    z
      .strictObject({
        kind: z.literal("positions"),
        positions: z.array(sample).max(maximumActors),
        sampledAtMs: milliseconds.optional(),
      })
      // An empty search still needs evidence of when the actor table was observed.
      .refine(({ positions, sampledAtMs }) => positions.length > 0 || sampledAtMs !== undefined),
    distance,
    z.strictObject({ kind: z.literal("unavailable") }),
  ]),
  replyFields = { requestId, result },
  positionQuery = { reply: replyFields, request: requestSchema };

type PositionRequest = z.output<typeof requestSchema>;
type IssuedPositionRequest = Readonly<
  PositionRequest & { requestId: string; issuedSequence: number; expiresAtMs: number }
>;
type PositionOutcome =
  | Readonly<{ kind: "positions"; positions: readonly Readonly<z.output<typeof sample>>[] }>
  | Readonly<z.output<typeof distance>>
  | Readonly<{ kind: "unavailable" | "timeout" | "stale" }>;

function validatePositionResult(
  request: PositionRequest,
  reply: z.output<typeof result>,
  nowMs: number,
): PositionOutcome {
  const stale = (sampledAtMs: number | undefined) =>
    sampledAtMs !== undefined &&
    (sampledAtMs > nowMs ||
      sampledAtMs < (request.notBeforeMs ?? 0) ||
      nowMs - sampledAtMs > request.maxAgeMs);
  if (reply.kind === "positions") {
    const ids = new Set(reply.positions.map((position) => position.actorId));
    const required = "required" in request ? (request.required ?? []) : [];
    if (
      "targetName" in request ||
      ids.size !== reply.positions.length ||
      ("actorIds" in request &&
        (ids.size !== request.actorIds.length || request.actorIds.some((id) => !ids.has(id)))) ||
      ("bnpcId" in request &&
        reply.positions.some((position) => position.bnpcId !== request.bnpcId)) ||
      required.some((field) => reply.positions.some((position) => position[field] === undefined))
    ) {
      return { kind: "unavailable" };
    }
    if (stale(reply.sampledAtMs) || reply.positions.some(({ sampledAtMs }) => stale(sampledAtMs))) {
      return { kind: "stale" };
    }
  } else if (reply.kind === "distance") {
    if (!("targetName" in request)) {
      return { kind: "unavailable" };
    }
    if (stale(reply.sampledAtMs)) {
      return { kind: "stale" };
    }
  }
  return reply;
}

export { positionQuery, validatePositionResult };
export type { IssuedPositionRequest, PositionOutcome, PositionRequest };

import type { z } from "zod";

type Result<Schema extends z.ZodType> =
  | { kind: "event"; event: Readonly<z.output<Schema>> }
  | { kind: "invalid" }
  | undefined;

// Unhandled families fall through; malformed observations must stop dispatch as invalid.
const normalizeObservation = <Schema extends z.ZodType>(
  schema: Schema,
  candidate: unknown,
): Result<Schema> => {
  if (candidate === undefined) {
    return undefined;
  }
  const result = schema.safeParse(candidate);
  return result.success
    ? { kind: "event", event: Object.freeze(result.data) }
    : { kind: "invalid" };
};

export { normalizeObservation };

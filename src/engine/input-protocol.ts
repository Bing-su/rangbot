import { z } from "zod";

const counter = z.number().int().nonnegative(),
  source = z.string().nonempty(),
  common = { elapsedMs: counter, sequence: counter, sourceId: source },
  inputProtocol = z.discriminatedUnion("kind", [
    z.strictObject({ ...common, imported: z.boolean(), kind: z.literal("log"), line: z.string() }),
    z.strictObject({ ...common, kind: z.literal("sourceLost") }),
    z.strictObject({ ...common, kind: z.literal("tick") }),
    z.strictObject({ ...common, kind: z.literal("reset") }),
    z.strictObject({
      ...common,
      distance: z.number().finite().nonnegative(),
      kind: z.literal("proximity"),
      watchId: z.number().int().positive(),
    }),
    z.strictObject({
      ...common,
      kind: z.literal("zoneSnapshot"),
      zoneId: z
        .string()
        .regex(/^[0-9a-f]{1,8}$/i)
        .refine((value) => !/^0+$/.test(value)),
    }),
  ]);

export default inputProtocol;

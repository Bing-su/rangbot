import { z } from "zod";

const counter = z.number().int().nonnegative(),
  source = z.string().nonempty(),
  common = { elapsedMs: counter, sequence: counter, sourceId: source },
  inputProtocol = z.discriminatedUnion("kind", [
    z.strictObject({ ...common, imported: z.boolean(), kind: z.literal("log"), line: z.string() }),
    z.strictObject({ ...common, kind: z.literal("sourceLost") }),
    z.strictObject({ ...common, kind: z.literal("tick") }),
    z.strictObject({ ...common, kind: z.literal("reset") }),
  ]);

export default inputProtocol;

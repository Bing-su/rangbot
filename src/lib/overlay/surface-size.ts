import { z } from "zod";

// Physical pixels share the host transport limits; e.g. 900 × 1600 fits one buffer.
const schema = z.strictObject({
    width: z.number().int().min(240).max(900),
    height: z.number().int().min(120).max(1600),
  }),
  defaults = { timeline: { width: 380, height: 440 }, alerts: { width: 560, height: 440 } },
  surfaceSize = { schema, defaults };

export { surfaceSize };

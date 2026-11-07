import { z } from "zod";

const percentage = z.number().int().min(0).max(100),
  schema = z.strictObject({ background: percentage, content: percentage }),
  defaults = {
    timeline: { background: 80, content: 100 },
    alerts: { background: 80, content: 100 },
  },
  surfaceOpacity = { percentage, schema, defaults };

export { surfaceOpacity };

import { z } from "zod";

// Scale text and icons within the independently sized windows, e.g. 125 means 1.25×.
const values = [75, 100, 125, 150] as const,
  schema = z.literal(values),
  defaultValue = 100 as const,
  overlayScale = { defaultValue, schema, values };

export { overlayScale };

import { z } from "zod";

// These percentages are the sizes accepted independently by the native host.
/* oxlint-disable no-magic-numbers -- The percentages define the supported sizes. */
const values = [75, 100, 125, 150] as const,
  schema = z.literal(values),
  defaultValue = 100 as const,
  overlayScale = { defaultValue, schema, values };

export default overlayScale;

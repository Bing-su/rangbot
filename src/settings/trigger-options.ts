import { z } from "zod";

// Keep encounter options bounded before they enter settings or a trigger resolver.
// Bound stored/received values; each encounter adds at most 64 declared defaults internally.
const triggerOptionKey = z
  .string()
  .regex(/^[A-Za-z0-9._-]+$/)
  .max(64);
const triggerOptions = z
  .unknown()
  // Zod drops this own key; reject it before parsing rather than silently losing saved data.
  .refine(
    (value) =>
      value === null ||
      value === undefined ||
      Object.getOwnPropertyDescriptor(value, "__proto__") === undefined,
    "Unsupported option key: __proto__",
  )
  .pipe(
    z
      .record(triggerOptionKey, z.string().max(256))
      .refine((value) => Object.keys(value).length <= 64),
  );

export { triggerOptionKey, triggerOptions };

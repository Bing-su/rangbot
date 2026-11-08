import { z } from "zod";

// Keep encounter options bounded before they enter settings or a trigger resolver.
// These limits bound persisted and in-memory content settings.
const triggerOptions = z
  .unknown()
  // Zod drops this own key; reject it before parsing rather than silently losing saved data.
  .refine(
    (value) => typeof value !== "object" || value === null || !Object.hasOwn(value, "__proto__"),
    "Unsupported option key: __proto__",
  )
  .pipe(
    z
      .record(
        z
          .string()
          .regex(/^[A-Za-z0-9._-]+$/)
          .max(64),
        z.string().max(256),
      )
      .refine((value) => Object.keys(value).length <= 64),
  );

export { triggerOptions };

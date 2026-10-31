import { z } from "zod";

// Keep encounter options bounded before they enter settings or a trigger resolver.
/* oxlint-disable no-magic-numbers -- These limits bound persisted and in-memory content settings. */
const triggerOptions = z
  .record(
    z
      .string()
      .regex(/^[A-Za-z0-9._-]+$/)
      .max(64),
    z.string().max(256),
  )
  .refine((value) => Object.keys(value).length <= 64);

export default triggerOptions;

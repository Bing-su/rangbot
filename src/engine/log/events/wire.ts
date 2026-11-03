import { z } from "zod";

// Share lexical checks across event families.
const parsedTime = z.string().regex(/^\[(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d\.\d{3}\]$/),
  networkTime = z.iso.datetime({ offset: true }),
  time = z.union([parsedTime, networkTime]),
  count = z.string().regex(/^\d+$/).transform(Number).pipe(z.number().int().nonnegative()),
  decimal = z
    .string()
    .regex(/^-?\d+(?:\.\d+)?$/)
    .transform(Number)
    .pipe(z.number().finite()),
  actDecimal = z
    .string()
    // ACT emits small coordinates in exponent form, e.g. -1.837917E-09.
    .regex(/^-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?$/)
    .transform(Number)
    .pipe(z.number().finite()),
  wire = { actDecimal, count, decimal, networkTime, parsedTime, time };

export { wire };

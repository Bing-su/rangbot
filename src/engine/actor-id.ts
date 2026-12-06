import { z } from "zod";

import { hexDigits, hexKey } from "./log/hex-field";

const actorIdSchema = z
    .string()
    .regex(hexDigits)
    .transform(hexKey)
    .pipe(z.string().max(8))
    .transform((value) =>
      value === "0" || value === "E0000000" ? undefined : value.padStart(8, "0"),
    ),
  normalizeActorId = (value: string): string | undefined => {
    return value === "" ? undefined : actorIdSchema.parse(value);
  },
  sameActor = (left: string | undefined, right: string | undefined): boolean => {
    if (left === undefined || right === undefined) {
      return false;
    }
    // Compare identities, not spelling; e.g. AB and 000000ab identify the same actor.
    const id = normalizeActorId(left);
    return id !== undefined && id === normalizeActorId(right);
  };

export { actorIdSchema, normalizeActorId, sameActor };

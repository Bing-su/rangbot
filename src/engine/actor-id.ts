import { z } from "zod";

const schema = z.string().regex(/^[0-9a-f]{1,8}$/i),
  normalizeActorId = (value: string): string | undefined => {
    if (value === "") {
      return undefined;
    }
    const id = schema.parse(value).toUpperCase().padStart(8, "0");
    return id === "00000000" || id === "E0000000" ? undefined : id;
  },
  sameActor = (left: string | undefined, right: string | undefined): boolean => {
    if (left === undefined || right === undefined) {
      return false;
    }
    // Compare identities, not spelling; e.g. AB and 000000ab identify the same actor.
    const id = normalizeActorId(left);
    return id !== undefined && id === normalizeActorId(right);
  };

export { normalizeActorId, sameActor };

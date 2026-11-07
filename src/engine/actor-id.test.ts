import { describe, expect, it, vi } from "vite-plus/test";

import { normalizeActorId, sameActor } from "./actor-id";

vi.setConfig({ testTimeout: 5000 });

describe("actor identity", () => {
  it.each(["AB", "ab", "000000ab"])("normalizes %s without changing identity", (id) => {
    expect(normalizeActorId(id)).toBe("000000AB");
    expect(sameActor(id, "000000AB")).toBe(true);
  });

  it.each([undefined, "", "0", "00000000", "e0000000"])(
    "does not identify a missing actor %s",
    (id) => {
      expect(sameActor(id, id)).toBe(false);
      expect(sameActor(id, "AB")).toBe(false);
    },
  );

  it("keeps distinct actor IDs separate", () => {
    expect(sameActor("AB", "AC")).toBe(false);
  });
});

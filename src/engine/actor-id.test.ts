import { array, assert, constantFrom, integer, oneof, property, string, tuple } from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";
import { ZodError } from "zod";

import { normalizeActorId, sameActor } from "./actor-id";

vi.setConfig({ testTimeout: 5000 });

// Exclude protocol sentinels so generated spellings always identify a real actor.
const actorNumber = oneof(
  integer({ min: 1, max: 0xdfffffff }),
  integer({ min: 0xe0000001, max: 0xffffffff }),
);

describe("actor identity", () => {
  it("preserves identity across case and leading-zero spellings and repeated normalization", () => {
    assert(
      property(actorNumber, integer({ min: 1, max: 16 }), (value, width) => {
        const canonical = value.toString(16).toUpperCase().padStart(8, "0"),
          spelling = value.toString(16).padStart(width, "0");
        expect(normalizeActorId(spelling)).toBe(canonical);
        expect(normalizeActorId(canonical)).toBe(canonical);
        expect(sameActor(spelling, canonical)).toBe(true);
        expect(sameActor(canonical, spelling)).toBe(true);
      }),
      { numRuns: 200 },
    );
  });

  it.each([undefined, "", "0", "00000000", "e0000000", "00e0000000"])(
    "does not identify a missing actor %s",
    (id) => {
      expect(sameActor(id, id)).toBe(false);
      expect(sameActor(id, "AB")).toBe(false);
    },
  );

  it("compares numeric identities rather than their spelling", () => {
    assert(
      property(actorNumber, actorNumber, (left, right) => {
        expect(
          sameActor(left.toString(16), right.toString(16).toUpperCase().padStart(8, "0")),
        ).toBe(left === right);
      }),
      {
        numRuns: 200,
        examples: [
          [0xab, 0xac],
          [0xab, 0xab],
        ],
      },
    );
  });

  it("rejects oversized IDs and non-hexadecimal characters", () => {
    const malformed = oneof(
      array(constantFrom("0", "a", "F"), { minLength: 8, maxLength: 20 }).map(
        (parts) => `a${parts.join("")}`,
      ),
      tuple(string({ maxLength: 7 }), constantFrom("g", "-", " ", "한")).map(
        ([text, invalid]) => text + invalid,
      ),
    );
    assert(
      property(malformed, (id) => {
        expect(() => normalizeActorId(id)).toThrow(ZodError);
      }),
      { numRuns: 100 },
    );
  });
});

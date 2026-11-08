import { assert, integer, property } from "fast-check";
import { expect, it, vi } from "vite-plus/test";

import { unsignedBits } from "./unsigned-bits";

vi.setConfig({ testTimeout: 5000 });

it("extracts unsigned protocol bit ranges including the high bit and the whole word", () => {
  assert(
    property(
      integer({ min: 0, max: 0xffffffff }),
      integer({ min: 0, max: 31 }),
      integer({ min: 1, max: 32 }),
      (word, offset, requestedWidth) => {
        const width = Math.min(requestedWidth, 32 - offset),
          bits = word.toString(2).padStart(32, "0"),
          // Text extraction is independent of the production arithmetic and JavaScript's signed bitwise shifts.
          expected = Number.parseInt(bits.slice(32 - offset - width, 32 - offset), 2);
        expect(unsignedBits(word, offset, width)).toBe(expected);
      },
    ),
    {
      numRuns: 200,
      examples: [
        [0, 0, 32],
        [0xffffffff, 0, 32],
        [0x80000000, 31, 1],
        [0xa0, 4, 4],
      ],
    },
  );
});

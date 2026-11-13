import { expect, it, vi } from "vite-plus/test";

import { beforeCastEnds, beforeEffectExpires } from "./timing";

vi.setConfig({ testTimeout: 5000 });

it.each([
  [8000, 5000],
  [3000, 0],
  [1000, 0],
  [0, 0],
])("warns three seconds before %d ms, clamped to receipt", (duration, expected) => {
  expect(beforeEffectExpires(3000)({ event: { durationMs: duration } })).toBe(expected);
  expect(beforeCastEnds(3000)({ event: { castTimeMs: duration } })).toBe(expected);
});

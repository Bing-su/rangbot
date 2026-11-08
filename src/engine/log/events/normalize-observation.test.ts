import { expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import { normalizeObservation } from "./normalize-observation";

vi.setConfig({ testTimeout: 5000 });

const schema = z.strictObject({ kind: z.literal("example"), count: z.coerce.number().int() });

it("distinguishes an unhandled family from a malformed observation", () => {
  expect(normalizeObservation(schema, undefined)).toBeUndefined();
  expect(normalizeObservation(schema, null)).toEqual({ kind: "invalid" });
  expect(normalizeObservation(schema, { kind: "example", count: "invalid" })).toEqual({
    kind: "invalid",
  });
  expect(normalizeObservation(schema, { kind: "example", count: 1, unexpected: true })).toEqual({
    kind: "invalid",
  });
});

it("keeps schema transformations and freezes the accepted event", () => {
  const result = normalizeObservation(schema, { kind: "example", count: "2" });
  expect(result).toEqual({ kind: "event", event: { kind: "example", count: 2 } });
  expect(result?.kind === "event" && Object.isFrozen(result.event)).toBe(true);
});

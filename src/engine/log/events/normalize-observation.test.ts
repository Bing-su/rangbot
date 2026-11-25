import { expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import { normalizeObservation } from "./normalize-observation";

vi.setConfig({ testTimeout: 5000 });

const schema = z.strictObject({ kind: z.literal("example"), count: z.coerce.number().int() });

it("distinguishes an unhandled family from a malformed observation", () => {
  const invalidCount = { kind: "example", count: "invalid" };
  const extraField = { kind: "example", count: 1, unexpected: true };
  expect(normalizeObservation(schema, undefined)).toBeUndefined();
  expect(normalizeObservation(schema, null)).toEqual({ kind: "invalid" });
  expect(normalizeObservation(schema, invalidCount)).toEqual({
    kind: "invalid",
  });
  expect(normalizeObservation(schema, extraField)).toEqual({
    kind: "invalid",
  });
});

it("keeps schema transformations and freezes the accepted event", () => {
  const candidate = { kind: "example", count: "2" };
  const result = normalizeObservation(schema, candidate);
  expect(result).toEqual({ kind: "event", event: { kind: "example", count: 2 } });
  expect(result?.kind === "event" && Object.isFrozen(result.event)).toBe(true);
});

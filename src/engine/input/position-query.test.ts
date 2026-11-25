import type { InputFixture } from "$project/tests/helpers/input-fixture";
import { expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import { positionQuery } from "./position-query";
vi.setConfig({ testTimeout: 5000 });
const schema = z.strictObject(positionQuery.reply);

it("requires a measurement time for an empty discovery", () => {
  const result = { kind: "positions", positions: [] };
  expect(schema.safeParse({ requestId: "discovery", result }).success).toBe(false);
  expect(
    schema.safeParse({ requestId: "discovery", result: { ...result, sampledAtMs: 0 } }).success,
  ).toBe(true);
});
it("preserves optional evidence requirements without constraining ordinary requests", () => {
  const request = { actorIds: ["40000001"], maxAgeMs: 1000, timeoutMs: 1000 };
  expect(positionQuery.request.parse(request)).toEqual(request);
  expect(
    positionQuery.request.parse({
      ...request,
      notBeforeMs: 500,
      required: ["heading", "health", "heading"],
    }),
  ).toEqual({ ...request, notBeforeMs: 500, required: ["heading", "health"] });
  expect(positionQuery.request.safeParse({ ...request, notBeforeMs: -1 }).success).toBe(false);
  expect(positionQuery.request.safeParse({ ...request, required: ["unknown"] }).success).toBe(
    false,
  );
});
it.each(["query-A_1.2", "2:0:1"])("accepts opaque correlation token %s", (requestId) => {
  expect(schema.parse({ requestId, result: { kind: "unavailable" } }).requestId).toBe(requestId);
});
it.each(["", 'quote"', "line\n", "pipe|", "x".repeat(129)])(
  "rejects unsafe correlation token %j",
  (requestId) => {
    expect(schema.safeParse({ requestId, result: { kind: "unavailable" } }).success).toBe(false);
  },
);
const reply = (heading: InputFixture) => ({
  requestId: "2:0",
  result: {
    kind: "positions",
    positions: [{ actorId: "40000001", x: 1, y: 2, sampledAtMs: 100, heading }],
  },
});
it.each([undefined, 0, -Math.PI, Math.PI / 2])(
  "accepts optional finite heading %s without changing coordinates",
  (heading) => {
    expect(schema.parse(reply(heading)).result).toMatchObject({
      kind: "positions",
      positions: [{ x: 1, y: 2, heading }],
    });
  },
);
it.each([null, "0", Number.NaN, Infinity, -Infinity])(
  "rejects malformed heading %s at the input boundary",
  (heading) => {
    expect(schema.safeParse(reply(heading)).success).toBe(false);
  },
);

it.each([0, -1, 1.5, 4_294_967_296, "17327", null])("rejects invalid NPC selector %s", (bnpcId) => {
  expect(positionQuery.request.safeParse({ bnpcId, maxAgeMs: 1000, timeoutMs: 1000 }).success).toBe(
    false,
  );
});
it("accepts a numeric NPC selector without mixing selection modes", () => {
  const request = { bnpcId: 17327, maxAgeMs: 1000, timeoutMs: 1000 };
  expect(positionQuery.request.parse(request)).toEqual(request);
  expect(positionQuery.request.safeParse({ ...request, actorIds: ["40000001"] }).success).toBe(
    false,
  );
});

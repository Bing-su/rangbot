import { expect, it, vi } from "vite-plus/test";
import { z } from "zod";

import { positionQuery } from "./position-query";
vi.setConfig({ testTimeout: 5000 });
const schema = z.strictObject(positionQuery.reply);
const reply = (heading: unknown) => ({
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

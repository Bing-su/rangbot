import type { PositionOutcome } from "$src/engine/input/position-query";
import { logInput } from "$src/engine/log/log-input";
import { expect, it, vi } from "vite-plus/test";

import { positionEvidence } from "./position-evidence";
import { world } from "./world";

vi.setConfig({ testTimeout: 5000 });
const id = "400000AB";
const parsed = logInput.read(`[12:00:00.000] 271 10F:${id}:0:00:00:100:145:0`).parsed;
if (parsed.kind !== "event") {
  throw new Error("Invalid position fixture");
}
const observed = world.observeActor(world.empty, parsed.event, { elapsedMs: 100, sequence: 1 });
const view = world.queries(observed, 200);
const query = (sampledAtMs: number, heading?: number): PositionOutcome => ({
  kind: "positions",
  positions: [{ actorId: id.toLowerCase(), x: 120, y: 165, sampledAtMs, heading }],
});

it.each([
  { sampledAtMs: 99, x: 100, heading: 0, selectedAt: 100 },
  { sampledAtMs: 100, x: 100, heading: 0, selectedAt: 100 },
  { sampledAtMs: 150, x: 120, heading: 1, selectedAt: 150 },
])(
  "selects a whole sample for reply at $sampledAtMs ms",
  ({ sampledAtMs, x, heading, selectedAt }) => {
    expect(positionEvidence(view, id, { maxAgeMs: 1000 }, query(sampledAtMs, 1))).toMatchObject({
      x,
      y: x === 100 ? 145 : 165,
      heading,
      sampledAtMs: selectedAt,
    });
  },
);

it("does not join a newer position-only reply to an older heading", () => {
  expect(positionEvidence(view, id, { maxAgeMs: 1000 }, query(150))).toMatchObject({
    x: 120,
    y: 165,
    heading: undefined,
    sampledAtMs: 150,
  });
  expect(
    positionEvidence(view, id, { maxAgeMs: 1000, required: "heading" }, query(150)),
  ).toMatchObject({
    x: 100,
    y: 145,
    heading: 0,
    sampledAtMs: 100,
  });
  expect(
    positionEvidence(
      world.queries(world.empty, 200),
      id,
      { maxAgeMs: 1000, required: "heading" },
      query(150),
    ),
  ).toBeUndefined();
});

it.each([
  { notBeforeMs: 100, replyAt: 99, expectedAt: 100 },
  { notBeforeMs: 101, replyAt: 150, expectedAt: 150 },
  { notBeforeMs: 150, replyAt: 150, expectedAt: 150 },
  { notBeforeMs: 151, replyAt: 150, expectedAt: undefined },
])("requires evidence at or after $notBeforeMs ms", ({ notBeforeMs, replyAt, expectedAt }) => {
  expect(
    positionEvidence(view, id, { maxAgeMs: 1000, notBeforeMs }, query(replyAt, 1))?.sampledAtMs,
  ).toBe(expectedAt);
});

it("keeps observation age separate from the already validated query budget", () => {
  const expired = world.queries(observed, 1101);
  expect(positionEvidence(expired, id, { maxAgeMs: 1000 })).toBeUndefined();
  expect(positionEvidence(expired, id, { maxAgeMs: 1000 }, query(1100, 1))).toMatchObject({
    x: 120,
    sampledAtMs: 1100,
  });
});

it("rejects changed actor generations even with a usable reply", () => {
  const generation = (view.actor(id).generation ?? 0) + 1;
  expect(positionEvidence(view, id, { maxAgeMs: 1000, generation }, query(150, 1))).toBeUndefined();
  expect(positionEvidence(view, undefined, { maxAgeMs: 1000 }, query(150, 1))).toBeUndefined();
});

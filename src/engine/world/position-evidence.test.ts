import { positionLookup } from "$src/content/position-lookup";
import type { PositionOutcome } from "$src/engine/input/position-query";
import { logInput } from "$src/engine/log/log-input";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import {
  inspectPositionEvidence,
  missingPositionRequest,
  positionEvidence,
} from "./position-evidence";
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

it("guarantees heading only for successful heading-required evidence", () => {
  const result = inspectPositionEvidence(view, id, { maxAgeMs: 1000, required: "heading" });
  if (result.kind !== "available") {
    throw new Error("Expected observed heading");
  }
  expectTypeOf(result.sample.heading).toEqualTypeOf<number>();
  expect(result.sample.heading).toBe(0);
  const position = positionEvidence(view, id, { maxAgeMs: 1000, required: "heading" });
  if (position === undefined) {
    throw new Error("Expected observed position");
  }
  expectTypeOf(position.heading).toEqualTypeOf<number>();
  const optional = inspectPositionEvidence(view, id, { maxAgeMs: 1000 });
  if (optional.kind !== "available") {
    throw new Error("Expected observed position");
  }
  expectTypeOf(optional.sample.heading).toEqualTypeOf<number | undefined>();
});

it("uses the same position criteria with each callback's world and a separate reply budget", () => {
  const position = positionLookup({ maxAgeMs: 200, required: "heading" }).withQuery({
    maxAgeMs: 50,
    timeoutMs: 80,
  });
  const actor = view.actor(id).reference;
  const later = world.queries(observed, 301);
  expect(position.request(view, actor)).toBeUndefined();
  expect(position.request(later, actor)).toEqual({
    actorIds: [id],
    maxAgeMs: 50,
    timeoutMs: 80,
    required: ["heading"],
  });
  const sample = position.sample(later, actor, query(300, 1));
  expectTypeOf<NonNullable<typeof sample>["heading"]>().toEqualTypeOf<number>();
  expect(sample).toMatchObject({ x: 120, y: 165, sampledAtMs: 300, heading: 1 });
  expect(position.sample(later, actor, query(300))).toBeUndefined();
  expect(position.sample(later, { id, generation: 999 }, query(300, 1))).toBeUndefined();
});

it.each(["", ":Heading:invalid", ":Heading:0:Heading:1"])(
  "preserves coordinates without borrowing an older heading: %s",
  (heading) => {
    const input = logInput.read(
      `[12:00:00.000] 261 105:Change:${id}:PosX:120:PosY:165:PosZ:0${heading}`,
    ).parsed;
    if (input.kind !== "event") {
      throw new Error("Invalid memory fixture");
    }
    const next = world.observeActor(observed, input.event, { elapsedMs: 150, sequence: 2 });
    const current = world.queries(next, 200);
    expect(positionEvidence(current, id, { maxAgeMs: 1000 })).toMatchObject({
      x: 120,
      y: 165,
      heading: undefined,
      sampledAtMs: 150,
    });
    expect(inspectPositionEvidence(current, id, { maxAgeMs: 1000, required: "heading" })).toEqual({
      kind: "missing",
      reason: "heading",
    });
    const timing = { maxAgeMs: 500, timeoutMs: 1000 };
    const actors = [current.actor(id).reference];
    expect(missingPositionRequest(current, actors, { maxAgeMs: 1000 }, timing)).toBeUndefined();
    expect(
      missingPositionRequest(current, actors, { maxAgeMs: 1000, required: "heading" }, timing),
    ).toEqual({ actorIds: [id], ...timing, required: ["heading"] });
  },
);

it("explains rejected evidence without accepting coordinates from another actor lifetime", () => {
  expect(inspectPositionEvidence(view, undefined, { maxAgeMs: 1000 })).toEqual({
    kind: "missing",
    reason: "invalidActor",
  });
  expect(inspectPositionEvidence(view, { id, generation: 999 }, { maxAgeMs: 1000 })).toEqual({
    kind: "missing",
    reason: "actorChanged",
  });
  expect(inspectPositionEvidence(view, id, { maxAgeMs: 99 })).toEqual({
    kind: "missing",
    reason: "stale",
  });
  expect(inspectPositionEvidence(world.queries(observed, 200, 2), id, { maxAgeMs: 1000 })).toEqual({
    kind: "missing",
    reason: "invalidated",
  });
  expect(inspectPositionEvidence(view, id, { maxAgeMs: 1000, notBeforeMs: 101 })).toEqual({
    kind: "missing",
    reason: "beforeWindow",
  });
  const empty = world.queries(world.empty, 200);
  expect(inspectPositionEvidence(empty, id, { maxAgeMs: 1000 })).toEqual({
    kind: "missing",
    reason: "unobserved",
  });
  expect(
    inspectPositionEvidence(empty, id, { maxAgeMs: 1000, required: "heading" }, query(150)),
  ).toEqual({ kind: "missing", reason: "heading" });
});

it("resolves actor references by ID and generation even without a prototype", () => {
  const reference = { id, generation: null };
  Object.setPrototypeOf(reference, null);
  expect(inspectPositionEvidence(view, reference, { maxAgeMs: 1000 })).toMatchObject({
    kind: "available",
    sample: { x: 100, y: 145, sampledAtMs: 100 },
  });

  const expiredReference = { id, generation: 999 };
  Object.setPrototypeOf(expiredReference, null);
  expect(inspectPositionEvidence(view, expiredReference, { maxAgeMs: 1000 })).toEqual({
    kind: "missing",
    reason: "actorChanged",
  });
});

it("requests only missing evidence with a separate query age budget", () => {
  const actor = view.actor(id).reference;
  const options = { maxAgeMs: 1000, notBeforeMs: 101, required: "heading" as const };
  const timing = { maxAgeMs: 500, timeoutMs: 1000 };
  expect(missingPositionRequest(view, [actor], { maxAgeMs: 1000 }, timing)).toBeUndefined();
  expect(missingPositionRequest(view, [actor], options, timing)).toEqual({
    actorIds: [id],
    ...timing,
    notBeforeMs: 101,
    required: ["heading"],
  });
  expect(
    missingPositionRequest(
      view,
      [actor, { id: id.toLowerCase(), generation: actor?.generation ?? null }],
      options,
      timing,
    ),
  ).toEqual({ actorIds: [id], ...timing, notBeforeMs: 101, required: ["heading"] });
  expect(missingPositionRequest(view, [{ id, generation: 999 }], options, timing)).toBeUndefined();
  expect(missingPositionRequest(view, [null], options, timing)).toBeUndefined();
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
  expect(
    positionEvidence(view, { id, generation }, { maxAgeMs: 1000 }, query(150, 1)),
  ).toBeUndefined();
  expect(positionEvidence(view, undefined, { maxAgeMs: 1000 }, query(150, 1))).toBeUndefined();
});

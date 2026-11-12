import { expect, it, vi } from "vite-plus/test";

import { actorPositions } from "./actor-positions";

vi.setConfig({ testTimeout: 5000 });
const first = {
  kind: "ActorSetPos",
  lineType: "271",
  messageType: "271",
  time: "12:00:00.000",
  id: "10FF0001",
  x: 100,
  y: 117,
  z: 0,
  heading: 0,
} as const;
const observed = actorPositions.observe(actorPositions.empty, first, {
  elapsedMs: 100,
  sequence: 1,
});

it("returns the latest coordinates, heading and receipt without changing older observations", () => {
  const event = { ...first, x: 75, y: 110, z: 2, heading: Math.PI };
  const positions = actorPositions.observe(observed, event, { elapsedMs: 200, sequence: 2 });
  expect(actorPositions.lookup(positions, "10ff0001", { elapsedMs: 300, maxAgeMs: 1000 })).toEqual({
    kind: "available",
    ageMs: 100,
    observation: { event, elapsedMs: 200, sequence: 2 },
  });
  expect(actorPositions.lookup(observed, first.id, { elapsedMs: 300, maxAgeMs: 1000 })).toEqual({
    kind: "available",
    ageMs: 200,
    observation: { event: first, elapsedMs: 100, sequence: 1 },
  });
});

it.each([
  { elapsedMs: 1100, kind: "available", ageMs: 1000 },
  { elapsedMs: 1101, kind: "stale", ageMs: 1001 },
])("returns $kind evidence at $elapsedMs ms", ({ elapsedMs, kind, ageMs }) => {
  expect(actorPositions.lookup(observed, first.id, { elapsedMs, maxAgeMs: 1000 })).toEqual({
    kind,
    ageMs,
    observation: { event: first, elapsedMs: 100, sequence: 1 },
  });
});

it("invalidates pre-boundary evidence and accepts a new observation at the minimum sequence", () => {
  const options = { elapsedMs: 300, maxAgeMs: 1000, minimumSequence: 2 };
  expect(actorPositions.lookup(observed, first.id, options)).toEqual({
    kind: "invalidated",
    reason: "encounter",
  });
  const event = { ...first, x: 75 };
  const updated = actorPositions.observe(observed, event, { elapsedMs: 250, sequence: 2 });
  expect(actorPositions.lookup(updated, first.id, options)).toEqual({
    kind: "available",
    ageMs: 50,
    observation: { event, elapsedMs: 250, sequence: 2 },
  });
});

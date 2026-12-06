import { logInput } from "$src/engine/log/log-input";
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

it("keeps the position collection immutable at runtime", () => {
  expect(Object.isFrozen(observed)).toBe(true);
  if (!(observed instanceof Map)) {
    throw new Error("Expected the internal position map");
  }
  expect(() => observed.clear()).toThrow(/frozen/);
  expect(actorPositions.lookup(observed, first.id, { elapsedMs: 100, maxAgeMs: 0 })).toMatchObject({
    kind: "available",
  });
});

it("finds an actor position through equivalent ID spellings", () => {
  const positions = actorPositions.observe(
    actorPositions.empty,
    { ...first, id: "0000002A" },
    {
      elapsedMs: 100,
      sequence: 1,
    },
  );
  const now = { elapsedMs: 100, maxAgeMs: 0 };
  expect(actorPositions.lookup(positions, "2a", now)).toMatchObject({ kind: "available" });
  expect(actorPositions.lookup(positions, "00000002A", now)).toMatchObject({ kind: "available" });
  expect(actorPositions.lookup(positions, "2b", now)).toEqual({ kind: "unobserved" });
});

it("accepts spawn coordinates without a heading and replaces the earlier pose", () => {
  const input = logInput.read(
    "[12:00:00.000] AddCombatant 03:10FF0001:Player:24:46:0000:28:World:0:0:30460:30460:10000:10000:0:0:75:110:2:",
  ).parsed;
  if (input.kind !== "event") {
    throw new Error("Invalid spawn fixture");
  }
  const positions = actorPositions.observe(observed, input.event, { elapsedMs: 200, sequence: 2 });
  expect(actorPositions.lookup(positions, first.id, { elapsedMs: 200, maxAgeMs: 0 })).toMatchObject(
    {
      kind: "available",
      observation: { event: { x: 75, y: 110, z: 2, heading: undefined }, sequence: 2 },
    },
  );
  const sample = actorPositions.lookup(positions, first.id, { elapsedMs: 200, maxAgeMs: 0 });
  if (sample.kind !== "available") {
    throw new Error("Expected spawn position");
  }
  expect(Object.isFrozen(sample.observation.event)).toBe(true);
});

it.each([
  { fields: "PosX:-1.8E-09:PosY:0:PosZ:0:Heading:0", available: true },
  { fields: "PosX:0:PosY:0:PosZ:0:Heading:0:PosX:0", available: false },
  { fields: "PosX:0:PosY:0", available: false },
  { fields: "PosX:1e999:PosY:0:PosZ:0:Heading:0", available: false },
])(
  "reads ACT memory numbers while requiring a complete unique sample: $fields",
  ({ fields, available }) => {
    const parsed = logInput.read(`[12:00:00.000] 261 105:Change:${first.id}:${fields}`).parsed;
    if (parsed.kind !== "event") {
      throw new Error("Invalid memory fixture");
    }
    const positions = actorPositions.observe(actorPositions.empty, parsed.event, {
      elapsedMs: 200,
      sequence: 2,
    });
    const result = actorPositions.lookup(positions, first.id, { elapsedMs: 200, maxAgeMs: 1000 });
    expect(result).toMatchObject(
      available
        ? {
            kind: "available",
            observation: { event: { x: -1.8e-9, y: 0, z: 0, heading: 0 }, sequence: 2 },
          }
        : { kind: "unobserved" },
    );
  },
);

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

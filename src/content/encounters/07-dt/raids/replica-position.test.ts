import { logInput } from "$src/engine/log/log-input";
import { world } from "$src/engine/world/world";
import { expect, it, vi } from "vite-plus/test";

import { replicaPoint, replicaRequest } from "./replica-position";

vi.setConfig({ testTimeout: 5000 });

const parsed = logInput.read("[12:00:00.000] 271 10F:40000010:0:00:00:100:145:0").parsed;
if (parsed.kind !== "event") {
  throw new Error("Invalid replica position fixture");
}
const observed = world.observeActor(world.empty, parsed.event, { elapsedMs: 100, sequence: 1 });
const view = world.queries(observed, 200);
const replica = { id: "40000010", generation: view.actor("40000010").generation ?? null };
const query = (sampledAtMs: number, heading?: number) => ({
  kind: "positions" as const,
  positions: [{ actorId: replica.id, sampledAtMs, x: 120, y: 165, heading }],
});

it("requests only missing replicas and rejects reused identities", () => {
  const missing = { id: "40000011", generation: null };
  expect(replicaRequest([replica], view)).toBeUndefined();
  expect(replicaRequest([replica, missing, missing], view)).toEqual({
    actorIds: [missing.id],
    maxAgeMs: 1000,
    timeoutMs: 1000,
  });
  const reused = { ...replica, generation: (replica.generation ?? 0) + 1 };
  expect(replicaRequest([missing, reused], view)).toBeUndefined();
  expect(replicaPoint(reused, view, query(150, 1))).toBeUndefined();
});

it.each([
  [29999, true],
  [30000, true],
  [30001, false],
] as const)("at age %i ms, observed position availability is %s", (ageMs, available) => {
  const current = world.queries(observed, 100 + ageMs);
  expect(replicaRequest([replica], current) === undefined).toBe(available);
  expect(replicaPoint(replica, current) !== undefined).toBe(available);
});

it("selects the newest usable sample and keeps observations on a timestamp tie", () => {
  expect(replicaPoint(replica, view, query(99, 1))).toMatchObject({ x: 100, heading: 0 });
  expect(replicaPoint(replica, view, query(100, 1))).toMatchObject({ x: 100, heading: 0 });
  expect(replicaPoint(replica, view, query(150, 1))).toMatchObject({ x: 120, heading: 1 });
});

it("uses older observed heading only when the caller requires heading", () => {
  expect(replicaPoint(replica, view, query(150))).toMatchObject({ x: 120, heading: undefined });
  expect(replicaPoint(replica, view, query(150), "heading")).toMatchObject({ x: 100, heading: 0 });
  const empty = world.queries(world.empty, 200);
  expect(replicaPoint({ ...replica, generation: null }, empty)).toBeUndefined();
  expect(replicaPoint({ ...replica, generation: null }, empty, query(150))).toMatchObject({
    x: 120,
  });
});

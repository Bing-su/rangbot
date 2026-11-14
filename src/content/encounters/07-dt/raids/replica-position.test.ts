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

it.each([
  "261 105:Remove:40000010",
  "RemoveCombatant 04:40000010:Actor:0:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0",
])("rejects a late query after an unknown-generation replica leaves via %s", (line) => {
  const input = logInput.read(`[12:00:00.000] ${line}`).parsed;
  if (input.kind !== "event") {
    throw new Error("Invalid removal fixture");
  }
  const removed = world.queries(
    world.observeActor(observed, input.event, { elapsedMs: 150, sequence: 2 }),
    200,
  );
  expect(replica.generation).toBeNull();
  expect(replicaRequest([replica], removed)).toBeUndefined();
  expect(replicaPoint(replica, removed, query(190, 1), "heading")).toBeUndefined();
});

it("requests only missing replicas and rejects reused identities", () => {
  const missing = { id: "40000011", generation: null };
  expect(replicaRequest([replica], view)).toBeUndefined();
  expect(replicaRequest([replica], view, "heading")).toBeUndefined();
  expect(replicaRequest([replica, missing, missing], view)).toEqual({
    actorIds: [missing.id],
    maxAgeMs: 1000,
    timeoutMs: 1000,
  });
  const reused = { ...replica, generation: (replica.generation ?? 0) + 1 };
  expect(replicaRequest([missing, reused], view)).toBeUndefined();
  expect(replicaPoint(reused, view, query(150, 1))).toBeUndefined();
});

it("requests missing facing without imposing it on coordinate-only consumers", () => {
  const input = logInput.read(
    "[12:00:00.000] 261 105:Change:40000010:PosX:100:PosY:145:PosZ:0",
  ).parsed;
  if (input.kind !== "event") {
    throw new Error("Invalid replica fixture");
  }
  const current = world.queries(
    world.observeActor(observed, input.event, { elapsedMs: 150, sequence: 2 }),
    200,
  );
  expect(replicaRequest([replica], current)).toBeUndefined();
  expect(replicaRequest([replica], current, "heading")).toEqual({
    actorIds: [replica.id],
    maxAgeMs: 1000,
    timeoutMs: 1000,
    required: ["heading"],
  });
  expect(replicaPoint(replica, current, undefined, "heading")).toBeUndefined();
  expect(replicaPoint(replica, current, query(190, 1), "heading")).toMatchObject({
    x: 120,
    heading: 1,
  });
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

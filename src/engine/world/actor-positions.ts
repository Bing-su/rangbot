import { contentHex } from "$src/engine/log/hex-field";
import type { LogEvent } from "$src/engine/log/log-event";
import { memoryNumber } from "$src/engine/log/memory-fields";
import { freeze } from "immer";

type AddedCombatant = Extract<LogEvent, { kind: "AddedCombatant" }>;
type Movement = Extract<LogEvent, { kind: "ActorMove" | "ActorSetPos" }>;
type PlacedCombatant = AddedCombatant & Pick<Movement, "x" | "y" | "z">;
type CombatantMemory = Extract<LogEvent, { kind: "CombatantMemory" }>;
type Coordinates = Pick<Movement, "x" | "y" | "z"> & { heading: number | undefined };
type PositionEvent =
  | Movement
  | (Omit<PlacedCombatant, "heading"> & Coordinates)
  | (CombatantMemory & Coordinates);
type Position = Readonly<{
  elapsedMs: number;
  event: Readonly<PositionEvent>;
  sequence: number;
}>;
type Invalidated = Readonly<{
  elapsedMs: number;
  kind: "invalidated";
  reason: "RemovedCombatant" | "CombatantMemory" | "AddedCombatant";
  sequence: number;
}>;
type Receipt = Pick<Position, "elapsedMs" | "sequence">;
type Positions = ReadonlyMap<string, Position | Invalidated>;

const empty: Positions = freeze(new Map<string, Position | Invalidated>()),
  hasPosition = (event: AddedCombatant): event is PlacedCombatant =>
    event.x !== "" && event.y !== "" && event.z !== "",
  memoryPosition = (event: CombatantMemory) => {
    // Keep one complete coordinate group; never borrow heading from an older delta.
    const posX = memoryNumber(event, "PosX"),
      posY = memoryNumber(event, "PosY"),
      posZ = memoryNumber(event, "PosZ"),
      heading = memoryNumber(event, "Heading");
    if (posX === undefined || posY === undefined || posZ === undefined) {
      return undefined;
    }
    return Object.freeze({ ...event, heading, x: posX, y: posY, z: posZ });
  },
  invalidate = (positions: Positions, actorId: string, invalidation: Invalidated): Positions => {
    const previous = positions.get(actorId);
    if (previous === undefined || "kind" in previous) {
      return positions;
    }
    // Keep the first invalidation of a tracked position without retaining its coordinates.
    // shortcut: removal markers live until reobservation or territory reset, revisit if long captures show growth.
    return freeze(new Map(positions).set(actorId, Object.freeze(invalidation)));
  },
  positionEvent = (event: LogEvent): PositionEvent | undefined => {
    if (event.kind === "CombatantMemory" && event.change !== "Remove") {
      return memoryPosition(event);
    }
    if (event.kind === "ActorMove" || event.kind === "ActorSetPos") {
      return event;
    }
    if (event.kind === "AddedCombatant" && hasPosition(event)) {
      return Object.freeze({ ...event, heading: event.heading === "" ? undefined : event.heading });
    }
    return undefined;
  },
  observe = (positions: Positions, event: LogEvent, source: Receipt): Positions => {
    const sample = positionEvent(event),
      { elapsedMs, sequence } = source;
    // An actor ID can be reused. An addition without a full position invalidates the old sample.
    if (
      event.kind === "RemovedCombatant" ||
      (event.kind === "CombatantMemory" &&
        (event.change === "Remove" || (event.change === "Add" && sample === undefined))) ||
      (event.kind === "AddedCombatant" && sample === undefined)
    ) {
      return invalidate(positions, contentHex(event.id, 8), {
        elapsedMs,
        kind: "invalidated",
        reason: event.kind,
        sequence,
      });
    }
    if (sample === undefined) {
      return positions;
    }
    // Keep only fields measured together in this observation.
    return freeze(
      new Map(positions).set(
        contentHex(sample.id, 8),
        Object.freeze({ elapsedMs, event: sample, sequence }),
      ),
    );
  },
  lookup = (
    positions: Positions,
    actorId: string,
    {
      elapsedMs,
      maxAgeMs,
      minimumSequence = 0,
    }: Readonly<{
      elapsedMs: number;
      maxAgeMs: number;
      minimumSequence?: number;
    }>,
  ) => {
    if (!Number.isSafeInteger(maxAgeMs) || maxAgeMs < 0) {
      throw new RangeError("Position freshness must be a nonnegative integer in milliseconds");
    }
    const key = contentHex(actorId, 8),
      observation = positions.get(key);
    if (observation === undefined) {
      return Object.freeze({ kind: "unobserved" as const });
    }
    if (observation.sequence < minimumSequence) {
      return Object.freeze({ kind: "invalidated" as const, reason: "encounter" as const });
    }
    if ("kind" in observation) {
      return observation;
    }
    // Use the ordered session clock, which advances identically in live input and replay.
    const ageMs = elapsedMs - observation.elapsedMs;
    if (ageMs > maxAgeMs) {
      return Object.freeze({ ageMs, kind: "stale" as const, observation });
    }
    return Object.freeze({ ageMs, kind: "available" as const, observation });
  },
  actorPositions = { empty, lookup, observe };

export { actorPositions };

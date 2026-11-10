import { wire } from "$src/engine/log/events/wire";
import type { LogEvent } from "$src/engine/log/log-event";

type AddedCombatant = Extract<LogEvent, { kind: "AddedCombatant" }>;
type Movement = Extract<LogEvent, { kind: "ActorMove" | "ActorSetPos" }>;
type PlacedCombatant = AddedCombatant & Pick<Movement, "heading" | "x" | "y" | "z">;
type CombatantMemory = Extract<LogEvent, { kind: "CombatantMemory" }>;
type Coordinates = Pick<Movement, "heading" | "x" | "y" | "z">;
type PositionEvent = Movement | PlacedCombatant | (CombatantMemory & Coordinates);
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
type Positions = Readonly<Partial<Record<string, Position | Invalidated>>>;

const empty: Positions = Object.freeze({}),
  hasPosition = (event: AddedCombatant): event is PlacedCombatant =>
    event.heading !== "" && event.x !== "" && event.y !== "" && event.z !== "",
  memoryPosition = (event: CombatantMemory) => {
    // A delta can omit coordinates. Only a complete, unambiguous group is a fresh sample.
    const coordinate = (key: string) => {
        const entries = event.entries.filter(([name]) => name === key);
        if (entries.length !== 1) {
          return undefined;
        }
        return wire.decimal.safeParse(entries[0]?.[1]).data;
      },
      posX = coordinate("PosX"),
      posY = coordinate("PosY"),
      posZ = coordinate("PosZ"),
      heading = coordinate("Heading");
    if (posX === undefined || posY === undefined || posZ === undefined || heading === undefined) {
      return undefined;
    }
    return Object.freeze({ ...event, heading, x: posX, y: posY, z: posZ });
  },
  invalidate = (positions: Positions, actorId: string, invalidation: Invalidated): Positions => {
    const previous = positions[actorId];
    if (previous === undefined || "kind" in previous) {
      return positions;
    }
    // Keep the first invalidation of a tracked position without retaining its coordinates.
    // shortcut: removal markers live until reobservation or territory reset, revisit if long captures show growth.
    return Object.freeze({ ...positions, [actorId]: Object.freeze(invalidation) });
  },
  positionEvent = (event: LogEvent): PositionEvent | undefined => {
    if (event.kind === "CombatantMemory" && event.change !== "Remove") {
      return memoryPosition(event);
    }
    if (event.kind === "ActorMove" || event.kind === "ActorSetPos") {
      return event;
    }
    if (event.kind === "AddedCombatant" && hasPosition(event)) {
      return event;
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
      return invalidate(positions, event.id.toUpperCase(), {
        elapsedMs,
        kind: "invalidated",
        reason: event.kind,
        sequence,
      });
    }
    if (sample === undefined) {
      return positions;
    }
    // Keep the emitted axes and heading from the complete observation.
    return Object.freeze({
      ...positions,
      [sample.id.toUpperCase()]: Object.freeze({ elapsedMs, event: sample, sequence }),
    });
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
    const key = actorId.toUpperCase(),
      observation = positions[key];
    if (observation === undefined || !Object.hasOwn(positions, key)) {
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

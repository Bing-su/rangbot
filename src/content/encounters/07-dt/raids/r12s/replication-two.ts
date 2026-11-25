import { type Direction16, type Direction8, directions8 } from "$src/content/api";

export type TetherAbility = "projection" | "defamation" | "stack" | "boss";
export type ReplicationStrategy = "none" | "dn" | "banana" | "nukemaru";
export type CloneAssignment = Readonly<{
  cloneId: string;
  playerId: string;
  direction: Direction8;
}>;
export type AbilityTether = Readonly<{
  sourceId: string;
  direction: Direction8 | null;
  ability: TetherAbility;
}>;
export type LockedTether = Readonly<{
  sourceId: string;
  playerId: string;
  direction: Direction8 | null;
}>;
export type ReplicationCollection = Readonly<{
  clones: readonly CloneAssignment[];
  abilities: readonly AbilityTether[];
  locks: readonly LockedTether[];
  conflicting: boolean;
}>;
export type PlayerAssignment = Readonly<{
  playerId: string;
  cloneDirection: Direction8;
  ability: TetherAbility | "none";
  tetherDirection: Direction8 | null;
}>;
export type ReplicationPlan = Readonly<{
  players: readonly PlayerAssignment[];
  order: readonly PlayerAssignment[];
  detectedStrategy: Exclude<ReplicationStrategy, "none"> | "unknown";
}>;

// Collections contain canonical actor IDs; keep personal lookup and conflict policy together.
export function playerClone(
  collection: ReplicationCollection,
  playerId: string | undefined,
): CloneAssignment | undefined {
  return playerId === undefined
    ? undefined
    : collection.clones.find((clone) => clone.playerId === playerId);
}

export function playerTether(
  collection: ReplicationCollection,
  playerId: string | undefined,
): AbilityTether | undefined {
  if (collection.conflicting || playerId === undefined) {
    return undefined;
  }
  const lock = collection.locks.find((value) => value.playerId === playerId);
  return lock === undefined
    ? undefined
    : collection.abilities.find((value) =>
        value.ability === "boss"
          ? value.sourceId === lock.sourceId
          : value.direction === lock.direction,
      );
}

export function playerAssignment(
  plan: ReplicationPlan | null,
  playerId: string | undefined,
): PlayerAssignment | undefined {
  return playerId === undefined
    ? undefined
    : plan?.players.find((value) => value.playerId === playerId);
}

export const emptyReplication = (): ReplicationCollection => ({
  clones: [],
  abilities: [],
  locks: [],
  conflicting: false,
});

// Keep exact duplicate observations idempotent; contradictory assignments poison this occurrence.
export function collectClone(
  state: ReplicationCollection,
  clone: CloneAssignment,
): ReplicationCollection {
  const previous = state.clones.find(
    (value) =>
      value.cloneId === clone.cloneId ||
      value.playerId === clone.playerId ||
      value.direction === clone.direction,
  );
  if (previous !== undefined) {
    return previous.cloneId === clone.cloneId &&
      previous.playerId === clone.playerId &&
      previous.direction === clone.direction
      ? state
      : { ...state, conflicting: true };
  }
  return { ...state, clones: [...state.clones, clone] };
}

export function collectAbility(
  state: ReplicationCollection,
  tether: AbilityTether,
): ReplicationCollection {
  const previous = state.abilities.find(
    (value) =>
      value.sourceId === tether.sourceId ||
      (value.direction !== null && value.direction === tether.direction),
  );
  if (previous !== undefined) {
    return previous.sourceId === tether.sourceId &&
      previous.direction === tether.direction &&
      previous.ability === tether.ability
      ? state
      : { ...state, conflicting: true };
  }
  return { ...state, abilities: [...state.abilities, tether] };
}

export function collectLock(
  state: ReplicationCollection,
  tether: LockedTether,
): ReplicationCollection {
  const previous = state.locks.find(
    (value) =>
      value.sourceId === tether.sourceId ||
      value.playerId === tether.playerId ||
      (value.direction !== null && value.direction === tether.direction),
  );
  if (previous !== undefined) {
    return previous.sourceId === tether.sourceId &&
      previous.playerId === tether.playerId &&
      previous.direction === tether.direction
      ? state
      : { ...state, conflicting: true };
  }
  return { ...state, locks: [...state.locks, tether] };
}

// Spawn order belongs to this mechanic; solving never mutates or consumes the remembered plan.
const spawnOrder: readonly Direction8[] = ["N", "S", "NE", "SW", "E", "W", "SE", "NW"];
type TetherInstruction = Readonly<{
  ability: TetherAbility | "none" | "any";
  rotation: "cw" | "ccw" | null;
}>;
const strategyTethers = {
  dn: {
    N: { ability: "boss", rotation: null },
    NE: { ability: "projection", rotation: "cw" },
    E: { ability: "stack", rotation: "cw" },
    SE: { ability: "defamation", rotation: "cw" },
    S: { ability: "none", rotation: null },
    SW: { ability: "defamation", rotation: "ccw" },
    W: { ability: "stack", rotation: "ccw" },
    NW: { ability: "projection", rotation: "ccw" },
  },
  banana: {
    N: { ability: "projection", rotation: "cw" },
    NE: { ability: "defamation", rotation: "cw" },
    E: { ability: "none", rotation: null },
    SE: { ability: "defamation", rotation: "ccw" },
    S: { ability: "projection", rotation: "ccw" },
    SW: { ability: "stack", rotation: "ccw" },
    W: { ability: "boss", rotation: null },
    NW: { ability: "stack", rotation: "cw" },
  },
  nukemaru: {
    N: { ability: "projection", rotation: "ccw" },
    NE: { ability: "stack", rotation: "ccw" },
    E: { ability: "boss", rotation: null },
    SE: { ability: "stack", rotation: "cw" },
    S: { ability: "projection", rotation: "cw" },
    SW: { ability: "defamation", rotation: "cw" },
    W: { ability: "none", rotation: null },
    NW: { ability: "defamation", rotation: "ccw" },
  },
} satisfies Record<Exclude<ReplicationStrategy, "none">, Record<Direction8, TetherInstruction>>;

export function desiredTether(
  direction: Direction8,
  strategy: ReplicationStrategy,
): TetherInstruction {
  return strategy === "none"
    ? { ability: "any", rotation: null }
    : strategyTethers[strategy][direction];
}

function completeCollection(state: ReplicationCollection): boolean {
  const counts = (ability: TetherAbility) =>
    state.abilities.filter((value) => value.ability === ability).length;
  return !(
    state.conflicting ||
    state.clones.length !== 8 ||
    state.locks.length !== 7 ||
    state.abilities.length !== 7 ||
    counts("boss") !== 1 ||
    counts("projection") !== 2 ||
    counts("defamation") !== 2 ||
    counts("stack") !== 2 ||
    !directions8.every((direction) => state.clones.some((clone) => clone.direction === direction))
  );
}

export function solveReplication(
  state: ReplicationCollection,
  windowClosed: boolean,
): ReplicationPlan | undefined {
  if (!windowClosed || !completeCollection(state)) {
    return undefined;
  }
  // Eight observed staging owners and all seven unique ability tethers establish the remaining owner.
  // Seven locks by themselves never establish that an unobserved player has no tether.
  const players: PlayerAssignment[] = [];
  const usedAbilities = new Set<string>();
  for (const clone of state.clones) {
    const lock = state.locks.find((value) => value.playerId === clone.playerId);
    const tether =
      lock === undefined
        ? undefined
        : state.abilities.find((value) =>
            value.ability === "boss"
              ? value.sourceId === lock.sourceId
              : value.direction === lock.direction,
          );
    if (lock !== undefined && tether === undefined) {
      return undefined;
    }
    if (tether !== undefined) {
      if (usedAbilities.has(tether.sourceId)) {
        return undefined;
      }
      usedAbilities.add(tether.sourceId);
    }
    players.push({
      playerId: clone.playerId,
      cloneDirection: clone.direction,
      ability: tether?.ability ?? "none",
      tetherDirection: tether?.direction ?? null,
    });
  }
  if (
    players.filter((value) => value.ability === "none").length !== 1 ||
    state.locks.some((lock) => !players.some((player) => player.playerId === lock.playerId))
  ) {
    return undefined;
  }
  const order = spawnOrder.flatMap((direction) =>
    players.filter((player) => player.cloneDirection === direction),
  );
  const strategies = ["dn", "banana", "nukemaru"] as const;
  const detectedStrategy = strategies.find((strategy) =>
    players.every(
      (player) => desiredTether(player.cloneDirection, strategy).ability === player.ability,
    ),
  );
  return {
    players,
    order,
    detectedStrategy: detectedStrategy ?? "unknown",
  };
}

function sidePosition(assignment: PlayerAssignment, east: boolean): Direction16 | undefined {
  if (assignment.ability === "boss") {
    return east ? "E" : "W";
  }
  if (assignment.ability === "none") {
    return east ? "W" : "E";
  }
  if (assignment.ability === "defamation") {
    const positions: Partial<Record<Direction8, Direction16>> = east
      ? { NW: "NNW", SW: "SSW" }
      : { NE: "NNE", SE: "SSE" };
    return positions[assignment.cloneDirection];
  }
  if (assignment.ability === "stack") {
    return east ? "E" : "W";
  }
  const positions: Partial<Record<Direction8, Direction16>> = east
    ? { N: "ENE", S: "ESE" }
    : { N: "WSW", S: "WNW" };
  return positions[assignment.cloneDirection] ?? (east ? "E" : "W");
}

export function initialPosition(
  assignment: PlayerAssignment,
  strategy: ReplicationStrategy,
): Direction16 | undefined {
  if (strategy === "none") {
    return undefined;
  }
  if (strategy === "banana" || strategy === "nukemaru") {
    return sidePosition(assignment, strategy === "nukemaru");
  }
  if (assignment.ability === "stack") {
    const positions = new Map<Direction8, Direction16>([
      ["E", "NNE"],
      ["W", "NNW"],
    ]);
    return positions.get(assignment.cloneDirection) ?? "N";
  }
  if (assignment.ability === "defamation") {
    const positions = new Map<Direction8, Direction16>([
      ["SW", "WSW"],
      ["SE", "ESE"],
    ]);
    return positions.get(assignment.cloneDirection);
  }
  return assignment.ability === "none" ? "S" : "N";
}

export function firstCloneReplay(
  plan: ReplicationPlan,
  playerId: string | undefined,
  isNear: boolean,
): { messageKey: string; values?: Readonly<Record<string, string>> } | undefined {
  const assignment = plan.players.find((player) => player.playerId === playerId);
  if (
    (plan.detectedStrategy === "banana" || plan.detectedStrategy === "nukemaru") &&
    assignment !== undefined
  ) {
    const proteans = assignment.ability === "projection" || assignment.ability === "stack";
    return {
      messageKey: `replicationReplay${plan.detectedStrategy}${proteans ? "Bait" : "Hitbox"}${isNear ? "Near" : "Far"}`,
    };
  }
  if (plan.detectedStrategy === "dn" && assignment !== undefined) {
    const proteans = assignment.ability === "projection" || assignment.ability === "stack";
    return {
      messageKey: `replicationReplay${isNear ? "Near" : "Far"}${proteans ? "Proteans" : "Stacks"}`,
    };
  }
  const [first, second, third, fourth] = plan.order;
  if (first === undefined || second === undefined || third === undefined || fourth === undefined) {
    return undefined;
  }
  return {
    messageKey: isNear ? "replicationReplayNearOrder" : "replicationReplayFarOrder",
    values: {
      first: first.ability,
      second: second.ability,
      third: third.ability,
      fourth: fourth.ability,
    },
  };
}

export function cloneFollowup(
  plan: ReplicationPlan,
  playerId: string | undefined,
  step: "second" | "third" | "fourth",
): { messageKey: string; severity: "info" | "alert" } | undefined {
  const strategy = plan.detectedStrategy;
  if (strategy !== "banana" && strategy !== "nukemaru") {
    return undefined;
  }
  const ability = plan.players.find((player) => player.playerId === playerId)?.ability;
  let group = "Unknown";
  if (ability === "projection" || ability === "stack") {
    group = "Protean";
  }
  if (ability === "defamation" || ability === "boss" || ability === "none") {
    group = "Stack";
  }
  const personal = step === "third" ? group === "Protean" : group === "Stack";
  return {
    messageKey: `replicationFollowup${strategy}${step}${group}`,
    severity: personal ? "alert" : "info",
  };
}

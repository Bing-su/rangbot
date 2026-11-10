import {
  type Direction8,
  type Point2,
  bearingRadians,
  direction8,
  rotate8,
} from "$src/content/api";

export type ReplicationOne = {
  debuffs: Readonly<Record<string, "fire" | "dark">>;
  conflicting: boolean;
  followup: boolean;
  fireActorId: string | null;
  fireActorConflict: boolean;
};

export function initialReplicationOne(): ReplicationOne {
  return {
    debuffs: {},
    conflicting: false,
    followup: false,
    fireActorId: null,
    fireActorConflict: false,
  };
}

export function collectDebuff(
  state: ReplicationOne,
  playerId: string,
  debuff: "fire" | "dark",
): ReplicationOne {
  const previous = state.debuffs[playerId];
  if (previous === debuff) {
    return state;
  }
  return {
    ...state,
    debuffs: { ...state.debuffs, [playerId]: debuff },
    conflicting: state.conflicting || previous !== undefined,
  };
}

// Six effects do not identify an unmarked player without the eight actual party owners.
export function replicationAssignment(
  state: ReplicationOne,
  playerId: string | undefined,
  party: readonly string[] | undefined,
): "fire" | "dark" | "unmarked" | "unknown" {
  if (playerId === undefined || state.conflicting) {
    return "unknown";
  }
  const own = state.debuffs[playerId];
  if (own !== undefined) {
    return own;
  }
  const effects = Object.entries(state.debuffs);
  const fire = effects.filter(([, effect]) => effect === "fire").length;
  const dark = effects.filter(([, effect]) => effect === "dark").length;
  return party?.length === 8 &&
    party.includes(playerId) &&
    effects.every(([id]) => party.includes(id)) &&
    fire === 2 &&
    dark === 4
    ? "unmarked"
    : "unknown";
}

export function fireLayout(
  point: Point2,
):
  | Readonly<{ fireIn: Direction8; fireOut: Direction8; darkIn: Direction8; darkOut: Direction8 }>
  | undefined {
  const bearing = bearingRadians({ x: 100, y: 100 }, point);
  if (bearing === undefined) {
    return undefined;
  }
  const direction = direction8(bearing);
  if (!["NE", "SE", "SW", "NW"].includes(direction)) {
    return undefined;
  }
  const opposite = rotate8(direction, 4);
  const inside = point.x > 94 && point.x < 106;
  return {
    fireIn: inside ? direction : opposite,
    fireOut: inside ? opposite : direction,
    darkIn: inside ? opposite : direction,
    darkOut: inside ? direction : opposite,
  };
}

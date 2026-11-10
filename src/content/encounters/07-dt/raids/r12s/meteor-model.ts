export type MeteorElement = "earth" | "wind" | "dark" | "fire";
export type MeteorPattern = readonly [MeteorElement, MeteorElement, MeteorElement, MeteorElement];
export type MeteorState = {
  pattern: MeteorPattern | null;
  conflictingPattern: boolean;
  pyretic: boolean;
  lightResistanceDown: boolean;
  lightPlayers: Record<string, boolean>;
  dooms: Record<string, string>;
};

export const initialMeteor = (): MeteorState => ({
  pattern: null,
  conflictingPattern: false,
  pyretic: false,
  lightResistanceDown: false,
  lightPlayers: {},
  dooms: {},
});

const firstPattern = ["earth", "wind", "dark", "fire"] as const;
const secondPattern = ["wind", "earth", "fire", "dark"] as const;

export function observeMeteor(state: MeteorState, kind: MeteorElement, x: number): MeteorState {
  const firstColumn = (x > 81 && x < 83) || (x > 109 && x < 111);
  const secondColumn = (x > 89 && x < 91) || (x > 117 && x < 119);
  if (!firstColumn && !secondColumn) {
    return state;
  }
  const first = (kind === "earth" || kind === "dark") === firstColumn;
  const pattern = first ? firstPattern : secondPattern;
  const conflict =
    state.conflictingPattern || (state.pattern !== null && state.pattern[0] !== pattern[0]);
  return { ...state, pattern: conflict ? null : pattern, conflictingPattern: conflict };
}

// A missing self sample retains the source's general south reminder, never an invented platform.
export function avoidEarthDirection(
  pattern: MeteorPattern | null,
  x: number | undefined,
): "south" | "in" | "southIn" {
  if (pattern === null || x === undefined) {
    return "south";
  }
  const earthInFirstColumn = pattern[0] === "earth";
  const playerOnWestPlatform = x < 100;
  const moveIn = earthInFirstColumn === playerOnWestPlatform;
  return moveIn ? "in" : "southIn";
}

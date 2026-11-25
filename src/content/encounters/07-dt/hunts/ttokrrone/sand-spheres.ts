type Quadrant = "topLeft" | "topRight" | "bottomLeft" | "bottomRight";
type Pattern = "front" | "back" | "frontRightBackLeft" | "frontLeftBackRight" | "unknown";
type Wave = { lastSeenMs: number; count: number; quadrants: readonly Quadrant[] };
export type TempestExtra = {
  sourceId: string;
  id: string;
  time: string;
  receivedAtMs: number;
  x: number;
  y: number;
  heading: number;
};
export type State = {
  wave: Wave | null;
  patterns: readonly Pattern[];
  nextPattern: number;
  rotated: boolean;
  tempestExtra: TempestExtra | null;
};

type End = "front" | "back";
type Flank = "left" | "middle" | "right";
export type SafeSpot = { end: End; flank: Flank };

export const arenaCentre = { x: 53, y: -825 };

// The source prefers the back half, then the right flank within the chosen half.
export const safeSpots = {
  front: [
    { end: "front", flank: "right" },
    { end: "front", flank: "left" },
    { end: "front", flank: "middle" },
  ],
  back: [
    { end: "back", flank: "right" },
    { end: "back", flank: "left" },
    { end: "back", flank: "middle" },
  ],
  frontRightBackLeft: [
    { end: "back", flank: "left" },
    { end: "front", flank: "right" },
  ],
  frontLeftBackRight: [
    { end: "back", flank: "right" },
    { end: "front", flank: "left" },
  ],
  unknown: [],
} satisfies Readonly<Record<Pattern, readonly SafeSpot[]>>;

export const initialState = (): State => ({
  wave: null,
  patterns: [],
  nextPattern: 0,
  rotated: false,
  tempestExtra: null,
});

function patternFromQuadrants(quadrants: readonly Quadrant[]): Pattern {
  const topLeft = quadrants.includes("topLeft");
  const topRight = quadrants.includes("topRight");
  const bottomLeft = quadrants.includes("bottomLeft");
  const bottomRight = quadrants.includes("bottomRight");
  if (topLeft && topRight) {
    return "front";
  }
  if (bottomLeft && bottomRight) {
    return "back";
  }
  if (topLeft && bottomRight) {
    return "frontRightBackLeft";
  }
  if (topRight && bottomLeft) {
    return "frontLeftBackRight";
  }
  return "unknown";
}

export function observeSphere(state: State, x: number, y: number, nowMs: number): State {
  const top = y <= arenaCentre.y;
  const right = x > arenaCentre.x;
  let quadrant: Quadrant;
  if (top) {
    quadrant = right ? "topRight" : "topLeft";
  } else {
    quadrant = right ? "bottomRight" : "bottomLeft";
  }
  const prior = state.wave;
  if (prior === null || nowMs - prior.lastSeenMs >= 1000) {
    return {
      ...state,
      wave: { count: 1, quadrants: [quadrant], lastSeenMs: nowMs },
      patterns: [...state.patterns, "unknown"],
    };
  }
  const wave = {
    count: prior.count + 1,
    quadrants: prior.quadrants.includes(quadrant)
      ? prior.quadrants
      : [...prior.quadrants, quadrant],
    lastSeenMs: nowMs,
  };
  // The encounter summons seven or eight orbs. Use the first six positions once the seventh arrives.
  return prior.count === 6
    ? {
        ...state,
        wave,
        patterns: [...state.patterns.slice(0, -1), patternFromQuadrants(prior.quadrants)],
      }
    : { ...state, wave };
}

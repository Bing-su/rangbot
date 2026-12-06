import {
  type ActorReference,
  type Direction8,
  type Point2,
  type RuleContext,
  bearingRadians,
  direction8,
} from "$src/content/api";

export const thordan = "King Thordan";
export const nidhogg = "Nidhogg";
export const hraesvelgr = "Hraesvelgr";
export const dragonKing = "Dragon-king Thordan";
export const grinnaux = "Ser Grinnaux";
export const adelphel = "Ser Adelphel";
export const janlenoux = "Ser Janlenoux";
export const center = { x: 100, y: 100 };
export const timing = { maxAgeMs: 500, timeoutMs: 500 };

export type Phase =
  | "door"
  | "prison"
  | "thordan"
  | "nidhogg"
  | "rescue"
  | "thordan-return"
  | "dragons"
  | "dragon-king";
export type Player = { id: string; name: string };
export type ChainMark = "circle" | "triangle" | "square" | "cross";
export type Dive = {
  number?: 1 | 2 | 3;
  direction?: "circle" | "up" | "down";
  x?: number;
  arrowGroup?: 1 | 2 | 3;
};
export type Side = "west" | "middle" | "east";
export type Move = "in" | "out" | "unknown";
export type State = {
  phase: Phase;
  markerOffset: number | null;
  emptyDimension: boolean;
  adelphel: ActorReference | null;
  adelphelJumped: boolean;
  brightwing: number;
  knights: Readonly<Record<string, readonly ActorReference[]>>;
  swordOne: Player | null;
  swordTwo: Player | null;
  meteors: readonly Player[];
  dives: Readonly<Record<string, Dive>>;
  previousDive: Readonly<Record<string, Side>>;
  diveWave: number;
  eyeOfTyrant: number;
  pendingEye: number;
  inOut: Move;
  waitingGeirskogul: boolean;
  stackAfterGeirskogul: boolean;
  eyeDive: number;
  thunder: readonly Player[];
  doom: readonly Player[];
  deathChains: Readonly<Record<string, Player & { mark: ChainMark }>>;
  glows: readonly string[];
  dragon: ActorReference | null;
  wings: number;
  spreads: readonly string[];
  stacks: readonly string[];
  flameCalled: boolean;
  vow: Player | null;
  giga: {
    center?: Point2 & { heading: number };
    first?: Point2;
    second?: Point2;
  };
};

export function initialState(): State {
  return {
    phase: "door",
    markerOffset: null,
    emptyDimension: false,
    adelphel: null,
    adelphelJumped: false,
    brightwing: 1,
    knights: {},
    swordOne: null,
    swordTwo: null,
    meteors: [],
    dives: {},
    previousDive: {},
    diveWave: 0,
    eyeOfTyrant: 0,
    pendingEye: 0,
    inOut: "unknown",
    waitingGeirskogul: false,
    stackAfterGeirskogul: false,
    eyeDive: 1,
    thunder: [],
    doom: [],
    deathChains: {},
    glows: [],
    dragon: null,
    wings: 0,
    spreads: [],
    stacks: [],
    flameCalled: false,
    vow: null,
    giga: {},
  };
}

export const markers = {
  slash: 0x00ea,
  circle: 0x0119,
  triangle: 0x011a,
  square: 0x011b,
  cross: 0x011c,
  tripleLeap: 0x014a,
  swordOne: 0x0032,
  swordTwo: 0x0033,
  meteor: 0x011d,
  dotOne: 0x013f,
  dotTwo: 0x0140,
  dotThree: 0x0141,
  leap: 0x000e,
  cauterize: 0x0014,
};

export const chainByMarker = new Map<number, ChainMark>([
  [markers.circle, "circle"],
  [markers.triangle, "triangle"],
  [markers.square, "square"],
  [markers.cross, "cross"],
]);

export function markerId({ state, event }: RuleContext<"headMarker", State>): number | undefined {
  return state.markerOffset === null
    ? undefined
    : Number.parseInt(event.markerId, 16) - state.markerOffset;
}

export function octant(position: Point2): Direction8 | undefined {
  const bearing = bearingRadians(center, position);
  return bearing === undefined ? undefined : direction8(bearing);
}

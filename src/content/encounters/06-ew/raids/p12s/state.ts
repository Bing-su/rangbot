import type { Direction8 } from "$src/content/api";

export const athena = "Athena";
export const pallas = "Pallas Athena";

export type Phase =
  | "superchain1"
  | "palladion"
  | "superchain2a"
  | "superchain2b"
  | "gaiaochos1"
  | "classical1"
  | "caloric"
  | "pangenesis"
  | "classical2"
  | "gaiaochos2";
export type Heat = "fire" | "wind";
export type Caloric = {
  round: number;
  beacons: Readonly<Record<string, string>>;
  group: Readonly<Record<string, { name: string; heat: Heat }>>;
  first: Heat | null;
  carrier: string | null;
  transfers: number;
};
export const newCaloric = (round = 0): Caloric => ({
  round,
  beacons: {},
  group: {},
  first: null,
  carrier: null,
  transfers: 0,
});
export type Gaiaochos = {
  round: number;
  clones: Readonly<Record<string, Direction8>>;
  geocentrism: "vertical" | "circle" | "horizontal" | null;
  linked: boolean;
  targets: readonly string[];
};
export const newGaiaochos = (round = 0): Gaiaochos => ({
  round,
  clones: {},
  geocentrism: null,
  linked: false,
  targets: [],
});
export type ConceptColor = "red" | "blue" | "yellow";
export type ConceptDebuff = "alpha" | "beta";
export type ConceptPair = "circle" | "triangle" | "square" | "cross";
export type ConceptSpot = {
  column: number;
  row: number;
  lean: "N" | "E" | "S" | "W";
};
export type Classical = {
  round: number;
  pair: ConceptPair | null;
  debuff: ConceptDebuff | null;
  board: Readonly<Record<number, ConceptColor>>;
  spot: ConceptSpot | null;
};
export const newClassical = (round = 0): Classical => ({
  round,
  pair: null,
  debuff: null,
  board: {},
  spot: null,
});

export type GenesisColor = "light" | "dark";
export type GenesisRole = "shortLight" | "shortDark" | "longLight" | "longDark" | "one" | "not";
export type Genesis = {
  called: boolean;
  assignments: Readonly<Record<string, { name: string; role: GenesisRole }>>;
  tilt: GenesisColor | null;
  lastTower: GenesisColor | null;
  towers: number;
};
export const newGenesis = (): Genesis => ({
  called: false,
  assignments: {},
  tilt: null,
  lastTower: null,
  towers: 0,
});

export type OrbEffect = "destination" | "out" | "in" | "protean" | "partners";
export type Orb = { id: string; x: number; y: number; effect: OrbEffect };
export type PartyFormation = "protean" | "partners";
export type Pole = "N" | "S";
export type WingSide = "left" | "right";
export type WingMove = "stay" | "swap";
export type Wing = {
  first: WingSide | null;
  startsAbove: boolean;
  second: WingSide | null;
  third: WingSide | null;
  casts: readonly string[];
};
export type Superchain = {
  orbs: readonly Orb[];
  wing: Wing;
  firstTwoB: Pole | null;
  secondTwoB: { direction: "E" | "W"; formation: PartyFormation } | null;
  twoA: { first: Pole; second: Pole; formation: PartyFormation } | null;
  tiles: readonly string[];
};
export const newWing = (): Wing => ({
  first: null,
  startsAbove: false,
  second: null,
  third: null,
  casts: [],
});
export const newSuperchain = (): Superchain => ({
  orbs: [],
  wing: newWing(),
  firstTwoB: null,
  secondTwoB: null,
  twoA: null,
  tiles: [],
});

export type Palladion = {
  number: number | null;
  candidates: Readonly<Record<string, Direction8>>;
  order: readonly string[];
  jumps: boolean;
  hits: number;
};
export const newPalladion = (): Palladion => ({
  number: null,
  candidates: {},
  order: [],
  jumps: false,
  hits: 0,
});

export type Engrave = {
  round: number;
  crystals: Readonly<Record<string, GenesisColor>>;
  towers: Readonly<Record<string, { name: string; color: GenesisColor }>>;
  tetherSide: "E" | "W" | null;
};
export const newEngrave = (round = 0): Engrave => ({
  round,
  crystals: {},
  towers: {},
  tetherSide: null,
});

export type State = {
  phase: Phase | null;
  expectedMarker: number | null;
  markerOffset: number | null;
  paradeigma: number;
  glaukopis: {
    id: string;
    second: {
      action: string;
      targetCount: number;
      targetIndices: readonly number[];
      hitFirstTank: boolean;
    } | null;
  } | null;
  graspTarget: string | null;
  gaiaochos: Gaiaochos;
  caloric: Caloric;
  classical: Classical;
  genesis: Genesis;
  chain: Superchain;
  engrave2: string | null;
  engrave: Engrave;
  palladion: Palladion;
};
export function initialState(): State {
  return {
    phase: null,
    expectedMarker: null,
    markerOffset: null,
    paradeigma: 0,
    glaukopis: null,
    graspTarget: null,
    gaiaochos: newGaiaochos(),
    caloric: newCaloric(),
    classical: newClassical(),
    genesis: newGenesis(),
    chain: newSuperchain(),
    engrave2: null,
    engrave: newEngrave(),
    palladion: newPalladion(),
  };
}

export function markerId(state: Readonly<State>, raw: string): number | undefined {
  const offset = state.markerOffset;
  return offset === null ? undefined : Number.parseInt(raw, 16) - offset;
}

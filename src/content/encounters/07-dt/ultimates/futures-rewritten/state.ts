import type { ActorReference, Direction8 } from "$src/content/api";

export type Element = "fire" | "lightning";
export type PartyActor = { id: string; name: string | null };
export type DarklitChain = readonly [PartyActor, PartyActor];
export type CrystallizeEffect = "red" | "blue" | "ice" | "wind" | "water" | "unholy" | "eruption";
export type CrystallizeState = {
  effects: Readonly<Record<string, { name: string; effects: readonly CrystallizeEffect[] }>>;
  hourglasses: Readonly<Record<string, Direction8>>;
  purple: readonly string[];
  startShown: boolean;
  tidal: readonly Direction8[];
};
export type RelativityDebuff = "shortFire" | "mediumFire" | "longFire" | "ice";
export type WaterDuration = "short" | "medium" | "long";
type EastWest = "east" | "west";

export type RelativityState = {
  debuffs: Readonly<Record<string, { name: string; debuff: RelativityDebuff }>>;
  lights: Readonly<Record<string, Direction8>>;
  yellow: readonly string[];
};

export type ApocalypseState = {
  debuffs: Readonly<Record<string, { name: string; duration: WaterDuration }>>;
  firstStackMs: number | null;
  originalSide: EastWest | null;
  firstStackSide: EastWest | null;
  start: Direction8 | null;
  rotation: 1 | -1 | null;
};

export function initialRelativity(): RelativityState {
  return { debuffs: {}, lights: {}, yellow: [] };
}

export function initialApocalypse(): ApocalypseState {
  return {
    debuffs: {},
    firstStackMs: null,
    originalSide: null,
    firstStackSide: null,
    start: null,
    rotation: null,
  };
}
export type FrostState = {
  mechanic: "diamond" | "mirror" | "rampant" | null;
  firstSlap: string | null;
  kick: "getIn" | "getOut" | null;
  icicles: readonly Direction8[];
  frigidTargets: readonly string[];
  holyDirection: Direction8 | null;
  puddles: readonly { id: string; name: string }[];
  firstHolyLight: boolean;
};

export function initialFrost(): FrostState {
  return {
    mechanic: null,
    firstSlap: null,
    kick: null,
    icicles: [],
    frigidTargets: [],
    holyDirection: null,
    puddles: [],
    firstHolyLight: false,
  };
}

export type State = {
  frost: FrostState;
  oracle: "relativity" | "apocalypse" | "darklit" | "crystallize" | "done" | null;
  relativity: RelativityState;
  apocalypse: ApocalypseState;
  darklit: { chains: readonly DarklitChain[]; stacks: readonly string[] };
  crystallize: CrystallizeState;
  utopian: "stacks" | "spread" | null;
  concealSafe: readonly Direction8[];
  placements: Readonly<Record<string, { facing: Direction8; actor: ActorReference }>> | null;
  faithTethers: readonly { id: string; element: Element }[] | null;
};

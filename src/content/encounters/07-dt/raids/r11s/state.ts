import type { Direction8 } from "$src/content/api";

export type Weapon = {
  id: string;
  type: "healerGroups" | "stack" | "protean";
  x: number;
  y: number;
  heading: number;
};

export type State = {
  phase: "one" | "arenaSplit" | "avalanche" | "ecliptic";
  weapons: readonly Weapon[];
  weaponMechCount: number;
  voidStardust: "spread" | "stack" | null;
  assaultEvolvedCount: number;
  domination: { vertical: number; horizontal: number; safe: readonly Direction8[] };
  maelstromCount: number;
  hasMeteor: boolean;
  fireballCount: number;
  meteorain: "westIn" | "westOut" | null;
  stretch: Direction8 | null;
  tethers: readonly string[];
  calledTether: boolean;
  calledBait: boolean;
  hasAtomic: boolean;
  heartbreakerCount: number;
  heartbreakerKnown: boolean;
};

export const initialState = (): State => ({
  phase: "one",
  weapons: [],
  weaponMechCount: 0,
  voidStardust: null,
  assaultEvolvedCount: 0,
  domination: { vertical: 0, horizontal: 0, safe: ["N", "E", "S", "W"] },
  maelstromCount: 0,
  hasMeteor: false,
  fireballCount: 0,
  meteorain: null,
  stretch: null,
  tethers: [],
  calledTether: false,
  calledBait: false,
  hasAtomic: false,
  heartbreakerCount: 0,
  heartbreakerKnown: false,
});

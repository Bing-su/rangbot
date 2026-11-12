import type { Direction8 } from "$src/content/api";

export type Phase = "one" | "adds" | "rage" | "moonlight" | "two" | "twofold" | "champion";
export type State = {
  platforms: number;
  phase: Phase;
  purgeTarget: string | null;
  group: number;
  element: "Stone" | "Wind" | null;
  predation: number;
  surges: number;
  firstTarget: string | null;
  markerWave: number;
  spread: boolean;
  stack: { id: string; name: string } | null;
  moonlightWave: number;
  shadowCount: number;
  cleaves: Record<string, Direction8>;
  dash: number;
  galeCount: number;
  galePersonal: boolean;
  decayCount: number;
  towerAxis: "EW" | "NS" | null;
  diagonal: "SENW" | "NESW" | null;
  crossing: string[];
  uv: boolean;
  beams: string[];
  hero: "In" | "Out" | null;
  twofoldYou: boolean;
  twofoldSide: "SE" | "SW" | null;
  twofoldWave: number;
  circuitClock: "CW" | "CCW" | null;
  circuitStart: number | null;
  circuitPlatform: number | null;
  circuitWave: number;
  barrage: string[];
};

export const initialState = (): State => ({
  platforms: 5,
  phase: "one",
  purgeTarget: null,
  group: 0,
  element: null,
  predation: 0,
  surges: 0,
  firstTarget: null,
  markerWave: 0,
  spread: false,
  stack: null,
  moonlightWave: 0,
  shadowCount: 0,
  cleaves: {},
  dash: 0,
  galeCount: 0,
  galePersonal: false,
  decayCount: 0,
  towerAxis: null,
  diagonal: null,
  crossing: [],
  uv: false,
  beams: [],
  hero: null,
  twofoldYou: false,
  twofoldSide: null,
  twofoldWave: 0,
  circuitClock: null,
  circuitStart: null,
  circuitPlatform: null,
  circuitWave: 0,
  barrage: [],
});

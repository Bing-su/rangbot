import type { Direction8 } from "$src/content/api";
import type { Replica } from "$src/content/encounters/07-dt/raids/replica-position";

export type Phase = "door" | "crosstail" | "twilight" | "midnight" | "sunrise";
export type Cleave = Replica & { first: boolean; side: "left" | "right" };
export type Sunrise = {
  debuff: { color: "blue" | "yellow"; long: boolean } | null;
  round: number;
  clone: Replica | null;
  towerAxis: "NS" | "EW" | null;
  cannons: (Replica & { color: "blue" | "yellow" })[];
  resolvedAtMs: number | null;
};
export const initialSunrise = (): Sunrise => ({
  debuff: null,
  round: 0,
  clone: null,
  towerAxis: null,
  cannons: [],
  resolvedAtMs: null,
});
export type State = {
  sunrise: ReturnType<typeof initialSunrise>;
  swords: {
    sequence: number;
    active: boolean;
    firstId: number | null;
    side: "left" | "right" | null;
    bossId: string;
    tethers: { sourceId: string; targetId: string; id: string; time: string }[];
    startAtMs: number | null;
    startAnnounced: boolean;
    routeAtMs: number | null;
    announced: boolean;
  };
  phase: Phase;
  sabbathSequence: number;
  mustardTargets: string[];
  kindlingTargets: string[];
  aetherial: "fireLeft" | "iceLeft" | "fireRight" | "iceRight" | null;
  twilightCleaves: Cleave[];
  twilightResolved: boolean;
  twilightSecond: Direction8 | null;
  midnightCardinalsFirst: boolean | null;
  midnightFirst: "gun" | "wings" | null;
  midnightSecond: "gun" | "wings" | null;
  streamColor: "blue" | "yellow" | null;
  streamSide: "N" | "S" | null;
  seenConductor: boolean;
  fieldHits: number;
  conductionTargets: string[];
  conductionPackets: Record<string, { sourceId: string; count: number; indices: number[] }>;
  electropeUses: number;
  mines: Record<string, { direction: string; hits: number; lastHitMs: number | null }>;
  star: "partners" | "spread" | null;
  condenser: "short" | "long" | null;
  condenserPlayers: Record<string, { name: string; duration: "short" | "long" }>;
  witchgleamHits: number;
  burstSafe: "in" | "out" | null;
  forkedLightning: boolean;
  seenBasicWitchHunt: boolean;
  bait: "near" | "far" | null;
  sequenceBait: "near" | "far" | null;
};

export const initialState = (): State => ({
  sunrise: initialSunrise(),
  swords: {
    sequence: 0,
    active: false,
    firstId: null,
    side: null,
    bossId: "",
    tethers: [],
    startAtMs: null,
    startAnnounced: false,
    routeAtMs: null,
    announced: false,
  },
  phase: "door",
  sabbathSequence: 0,
  mustardTargets: [],
  kindlingTargets: [],
  aetherial: null,
  twilightCleaves: [],
  twilightResolved: false,
  twilightSecond: null,
  midnightCardinalsFirst: null,
  midnightFirst: null,
  midnightSecond: null,
  streamColor: null,
  streamSide: null,
  seenConductor: false,
  fieldHits: 0,
  conductionTargets: [],
  conductionPackets: {},
  electropeUses: 0,
  mines: {},
  star: null,
  condenser: null,
  condenserPlayers: {},
  witchgleamHits: 0,
  burstSafe: null,
  forkedLightning: false,
  seenBasicWitchHunt: false,
  bait: null,
  sequenceBait: null,
});

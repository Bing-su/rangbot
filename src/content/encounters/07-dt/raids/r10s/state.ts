import type { Cardinal } from "$src/content/encounters/07-dt/raids/xtremes-wave";

export type Snaking = {
  element: "water" | "fire";
  mechanic: "protean" | "stack" | "buster";
};

export type State = {
  phase: "one" | "snaking" | "arenaSplit" | "xtremeSnaking";
  dareCount: number;
  waveDirection: Cardinal | "unknown";
  snakings: readonly Snaking[];
  snakingRound: number;
  snakingDebuff: "fire" | "water" | null;
};

export const initialState = (): State => ({
  phase: "one",
  dareCount: 0,
  waveDirection: "unknown",
  snakings: [],
  snakingRound: 0,
  snakingDebuff: null,
});

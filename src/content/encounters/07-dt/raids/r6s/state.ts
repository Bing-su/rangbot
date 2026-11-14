import type { Direction8 } from "$src/content/api";

export type Cloud = {
  id: string;
  angle: number;
  explosions: number;
  waitingForMove: boolean;
};

export type Drawing = "marl" | "succ" | "bomb" | "wing";
export type Style = { red: Drawing; blue: Drawing; tetherCount: number };

export type State = {
  tint: "warm" | "cool" | null;
  style: Style | null;
  tethers: Record<string, string>;
  drawingPlacements: Record<string, Direction8 | null>;
  cloud: Cloud | null;
  firstTowersGone: boolean;
  towers: string[];
};

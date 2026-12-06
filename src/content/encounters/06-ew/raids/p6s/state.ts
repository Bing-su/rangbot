import type { ActorReference } from "$src/content/api";

export const source = "Hegemone";
export type PredationSide = "left" | "right";
export type TilePattern = "cross" | "diagonal";

export type State = {
  markerOffset: number | null;
  cellCount: number;
  exocleaverSeen: boolean;
  poly: number;
  polyAction: string | null;
  tiles: Readonly<Record<string, TilePattern>>;
  tileActors: readonly ActorReference[];
  frontBackTile: string | null;
  sideTile: string | null;
  cachexiaSafeSide: PredationSide | null;
  predationSide: PredationSide | null;
  predationDurationMs: number | null;
  predationCount: number;
  darkSpheres: readonly string[];
};

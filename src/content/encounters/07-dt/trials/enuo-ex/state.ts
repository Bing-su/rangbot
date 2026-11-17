import type { Direction8 } from "$src/content/api";
import type { PortalDirection, Rotation } from "$src/content/encounters/07-dt/trials/enuo-geometry";

export type Portal = { sourceId: string; direction: PortalDirection; shape: "circle" | "donut" };
export type Passage = {
  sourceId: string;
  atMs: number;
  x: number;
  y: number;
  heading: number;
  ability: string;
};

export type State = {
  rotation: Rotation;
  gazeCone: Direction8 | null;
  darkOrbs: Direction8[];
  stack: "healers" | "party" | "unknown";
  portals: Portal[];
  passages: Passage[];
  flareTargets: string[];
  towers: Direction8[];
  cones: string[];
};

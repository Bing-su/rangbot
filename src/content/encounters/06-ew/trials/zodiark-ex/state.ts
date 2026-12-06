import type { cardinals } from "$src/content/api";

export type Cardinal = (typeof cardinals)[number];
export type SigilCast = { actorId: string; abilityId: string; x: number };

export type EclipseState = {
  flags: readonly string[];
  locations: readonly string[];
  explosions: number;
};

export type ZodiarkState = {
  paradeigmaNumber: number;
  animalLocations: readonly string[];
  firebarFlags: string | null;
  lastSigilDir: Cardinal | null;
  portalRevision: number;
  frontSigils: readonly SigilCast[];
  firstLaser: "laserSides" | "laserMiddle" | "unresolved" | null;
  seenAdikia: boolean;
  styxCount: number;
  eclipse: EclipseState;
};

export const zodiark = "Zodiark";

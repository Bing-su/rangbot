import type { Point2 } from "$src/content/api";

export type Platform = "N" | "S";
export type StatueCorner = "frontRight" | "backLeft";

export type TabletState = {
  chisel: Record<string, string>;
  rotation: number | null;
  frontAtRotation: boolean;
  cometeorAt: number | null;
  cometeor: "out" | "inKnockback" | null;
  cometTargets: Record<string, Platform>;
  meteorApplication: number | null;
  meteorSide: Platform | null;
  statueSummonAt: number | null;
  statueCorner: StatueCorner | null;
  towers: Platform | null;
  npcs: Record<string, Point2 & { atMs: number; npc: "meteor" | "statue" }>;
};

export function initialTabletState(): TabletState {
  return {
    chisel: {},
    rotation: null,
    frontAtRotation: false,
    cometeorAt: null,
    cometeor: null,
    cometTargets: {},
    meteorApplication: null,
    meteorSide: null,
    statueSummonAt: null,
    statueCorner: null,
    towers: null,
    npcs: {},
  };
}

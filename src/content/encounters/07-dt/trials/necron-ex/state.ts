import type { ActorReference } from "$src/content/api";

export type ReapingDirection = "out" | "in" | "middle" | "sides";
export type SpecterRow = "north" | "middle" | "south";

export type State = {
  mementoCasts: number;
  reapingCasts: number;
  reapingDirections: ReapingDirection[];
  grandCrossTargets: string[];
  specterCasts: number;
  specterRows: SpecterRow[];
  circleCasts: number;
  cropActors: Record<string, ActorReference>;
  cropOrder: ReapingDirection[];
  macabreTowers: number;
};

import type { ActorReference } from "$src/content/api";

export const source = "Agdistis";
export type Harvest = "famine" | "death" | "war";
export type Purgation = "stack" | "spread";

export type State = {
  fruit: number;
  eggs: readonly ActorReference[];
  markerOffset: number | null;
  roots: number;
  bonds: Purgation | null;
  harvest: Harvest | null;
  purgation: readonly (Purgation | null)[];
  inPurgation: boolean;
  purgationIndex: number;
  purgationResolved: number;
  purgationResolvedAtMs: number | null;
};

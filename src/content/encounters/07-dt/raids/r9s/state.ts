import type { Direction16, Point2 } from "$src/content/api";

export const coffinLanes = ["outerWest", "innerWest", "innerEast", "outerEast"] as const;
export type CoffinLane = (typeof coffinLanes)[number];
export type BatRing = "inner" | "middle";
export type State = {
  bats: Record<BatRing, readonly { actorId: string; direction: Direction16 | null }[]>;
  coffins: readonly CoffinLane[];
  flails: readonly Point2[];
  satisfiedCount: number;
  hellAwaitsAvoidUntilMs: number | null;
};

export const initialState = (): State => ({
  bats: { inner: [], middle: [] },
  coffins: [],
  flails: [],
  satisfiedCount: 0,
  hellAwaitsAvoidUntilMs: null,
});

import type { Side } from "$src/content/api";

import type { PositionState } from "./positions";

export const grief = "Eminent Grief";
export const eater = "Devoured Eater";
export const info = { severity: "info" } as const;

export type State = PositionState & {
  offerings: Record<string, number>;
  blade: "sides" | "middle" | null;
  followup: "ball" | "chains" | null;
  hellishEarth: boolean;
  eruptions: number;
  lashings: Side | null;
  sinBearer: boolean;
};

export function quantumLevel({ offerings }: Pick<State, "offerings">): number {
  return Object.values(offerings).reduce((total, count) => total + count, 0);
}

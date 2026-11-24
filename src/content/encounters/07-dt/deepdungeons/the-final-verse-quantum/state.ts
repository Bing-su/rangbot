import type { Side } from "$src/content/api";
import type { ComboState } from "$src/content/encounters/07-dt/deepdungeons/final-verse-mechanics";

import type { PositionState } from "./positions";

export type State = PositionState &
  ComboState & {
    offerings: Record<string, number>;
    hellishEarth: boolean;
    eruptions: number;
    lashings: Side | null;
    sinBearer: boolean;
  };

export function quantumLevel({ offerings }: Pick<State, "offerings">): number {
  return Object.values(offerings).reduce((total, count) => total + count, 0);
}

import type { ActorReference, RelativeDirection } from "$src/content/api";

export type Seal = "fire" | "wind" | "thunder" | "rain";

export type State = {
  seals: readonly Seal[];
  tatami: readonly string[];
  kasumi: { first: RelativeDirection | null } | null;
  summon: string | null;
  thralls: readonly ActorReference[];
  piped: boolean;
};

export const initialState = (): State => ({
  seals: [],
  tatami: [],
  kasumi: null,
  summon: null,
  thralls: [],
  piped: false,
});

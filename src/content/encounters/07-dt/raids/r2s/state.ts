export type VenomType = "alpha" | "beta";
export type VenomPlayer = { id: string; name: string };
export type State = {
  beat: 1 | 2 | 3 | null;
  oneHeartStart: boolean;
  tankTargets: string[];
  spreadTargets: string[];
  stored: "partners" | "spread" | null;
  poison: "short" | "long" | null;
  venom: Record<VenomType, (VenomPlayer | null)[]>;
};

export const initialState = (): State => ({
  beat: null,
  oneHeartStart: false,
  tankTargets: [],
  spreadTargets: [],
  stored: null,
  poison: null,
  venom: { alpha: [null, null, null, null], beta: [null, null, null, null] },
});

import type { RelativeDirection } from "$src/content/api";

export type Turn = "cw" | "ccw";
export type Reload = { actions: readonly string[]; failed: readonly number[] };
export type State = {
  armaments: number;
  ketudukeActive: boolean;
  bossTurn: Turn | null;
  playerTurn: Turn | null;
  blightSafe: RelativeDirection | null;
  reload: Reload | null;
};

export const initialState = (): State => ({
  armaments: 0,
  ketudukeActive: false,
  bossTurn: null,
  playerTurn: null,
  blightSafe: null,
  reload: null,
});

import type { Direction8, Point2, Side } from "$src/content/api";
import type { Replica } from "$src/content/encounters/07-dt/raids/replica-position";

export type Cleave = Replica & { side: Side };
export type State = {
  expectedBlasts: number;
  blasts: Direction8[];
  sparkCount: number;
  sparkOpeningKnown: boolean;
  cleaves: Cleave[];
  witchFirst: (Point2 & { atMs: number }) | null;
  witchUntilMs: number;
};
export const initialState = (): State => ({
  expectedBlasts: 0,
  blasts: [],
  sparkCount: 0,
  sparkOpeningKnown: false,
  cleaves: [],
  witchFirst: null,
  witchUntilMs: 0,
});

import type { ActorReference, Point2, RelativeDirection } from "$src/content/api";

export type Status = {
  readonly target: string;
  readonly targetId: string;
  readonly effectId: string;
  readonly durationMs: number;
};

export type Stack = "melee" | "role" | "partner" | "stack";
export type Group = Stack | "spread";
export type Range = "in" | "out";
export type PartyMember = { id: string; name: string };
export type Wailing = {
  round: number;
  effects: readonly Status[];
  first: Group | null;
  second: Group | null;
  vortex: { range: Range; firstImpactId: string } | null;
};
export type Color = "blue" | "orange";
export type Tower = Partial<Record<Color, Status>>;
export type Rotation = { direction: RelativeDirection; color: "red" | "blue" };
export type Marker = { id: string; direction: RelativeDirection };
export type Tether = { sourceId: string; targetId: string; target: string };
export type State = {
  yukiAttacked: boolean;
  smokeaters: number;
  smokeaterAction: string | null;
  rairin: readonly (Point2 & { id: string })[];
  wailing: Wailing;
  thralls: readonly ActorReference[];
  reisho: number;
  ghosts: readonly PartyMember[];
  ghostTask: "spread" | "tower" | null;
  sparks: { round: number; effects: readonly Status[]; second: Group | null };
  towers: readonly Tower[];
  towerStep: number;
  rousingCastEndsMs: number | null;
  malformed: readonly Status[];
  personalTowers: readonly string[];
  kasumi: readonly Rotation[];
  kasumiFollowups: readonly [Rotation, Rotation] | null;
  fireLines: readonly string[];
  invocation: readonly Status[];
  invocationAnnounced: boolean;
  invocationFollowup: Group | null;
  shadow: {
    opening: { kind: "fleeting" | "double"; expiresAtMs: number } | null;
    tethers: readonly Tether[];
    directions: readonly Marker[];
    accursedEdge: Point2 | null;
    axis: "x" | "y" | null;
    soldiers: boolean;
  };
};

export const initialState = (): State => ({
  yukiAttacked: false,
  smokeaters: 0,
  smokeaterAction: null,
  rairin: [],
  wailing: { round: 0, effects: [], first: null, second: null, vortex: null },
  thralls: [],
  reisho: 0,
  ghosts: [],
  ghostTask: null,
  sparks: { round: 0, effects: [], second: null },
  towers: [{}, {}, {}, {}],
  towerStep: 0,
  rousingCastEndsMs: null,
  malformed: [],
  personalTowers: [],
  kasumi: [],
  kasumiFollowups: null,
  fireLines: [],
  invocation: [],
  invocationAnnounced: false,
  invocationFollowup: null,
  shadow: {
    opening: null,
    tethers: [],
    directions: [],
    accursedEdge: null,
    axis: null,
    soldiers: false,
  },
});

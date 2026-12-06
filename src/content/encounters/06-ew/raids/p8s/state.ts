import type { ActorReference, Direction8, Point2 } from "$src/content/api";

export const source = "Hephaistos";
export const center = { x: 100, y: 100 };
export const queryTiming = { maxAgeMs: 500, timeoutMs: 500 };

export type Motion = "impact" | "crush";
export type NamedTarget = { id: string; name: string };
export type Letter = "alpha" | "beta" | "gamma";
export type Concept = Letter | "primal" | `short-${Letter}` | `long-${Letter}`;
export type Splice = "solo" | "multi" | "super";
export type Color = "green" | "blue" | "purple";
export type SnakeTarget = {
  name: string;
  firstOrder?: 1 | 2;
  firstEffect?: "gaze" | "poison";
  earlyGaze?: boolean;
  secondEffect?: "shriek" | "stack";
};
export type State = {
  final: boolean;
  conceptual: "spread" | "stacks" | null;
  clone: "bird" | "snake" | null;
  flareTargets: readonly string[];
  torches: readonly ActorReference[];
  vents: readonly ActorReference[];
  ventKind: "initial" | "later" | null;
  footfalls: readonly { direction: Direction8; motion: Motion }[];
  footfallsKey: string | null;
  footfallsConcept: "healerGroups" | "partnerStacks" | null;
  trailblaze: number;
  torchSide: "E" | "W" | null;
  gorgons: readonly { id: string; position: Point2 }[];
  gorgonWave: number;
  secondSnakes: boolean;
  gorgospit: boolean;
  snakeTargets: Readonly<Record<string, SnakeTarget>>;
  upliftExecutions: readonly string[];
  seenAlignmentResolution: boolean;
  alignmentFollowup: "stack" | "spread" | null;
  alignmentTargets: readonly NamedTarget[];
  inverse: readonly string[];
  concepts: Readonly<Record<string, { name: string; concept?: Concept; splice?: Splice }>>;
  channel: number;
  colors: readonly Color[];
  fireExecutions: readonly string[];
  tower: number | null;
  flare: number;
  deformation: readonly NamedTarget[];
  dominion: boolean;
};

export function initialState(): State {
  return {
    final: false,
    conceptual: null,
    clone: null,
    flareTargets: [],
    torches: [],
    vents: [],
    ventKind: null,
    footfalls: [],
    footfallsKey: null,
    footfallsConcept: null,
    trailblaze: 0,
    torchSide: null,
    gorgons: [],
    gorgonWave: 0,
    secondSnakes: false,
    gorgospit: false,
    snakeTargets: {},
    upliftExecutions: [],
    seenAlignmentResolution: false,
    alignmentFollowup: null,
    alignmentTargets: [],
    inverse: [],
    concepts: {},
    channel: 0,
    colors: [],
    fireExecutions: [],
    tower: null,
    flare: 0,
    deformation: [],
    dominion: false,
  };
}

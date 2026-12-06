import {
  type ActorReference,
  type EncounterTrigger,
  type Point2,
  bearingRadians,
  callout,
  direction16,
  directions16,
  hasCoordinate,
  missingPositionRequest,
  positionEvidence,
} from "$src/content/api";

type Flow = "north" | "middle" | "south";
type Target = { id: string; name: string };
export type State = {
  phase: "one" | "two";
  sableExecutions: readonly string[];
  blasts: Readonly<Record<string, Point2>>;
  blastWave: number;
  busters: readonly string[];
  stack: Target | null;
  forkedOnYou: boolean;
  blackHoleOnYou: boolean;
  flareMechanic: "stack" | "spread" | null;
  noxTargets: readonly string[];
  flow: Flow | null;
};
type BlastCapture = { actor: ActorReference | null; wave: number };

export const boss = "Zeromus";
const center = { x: 100, y: 100 };
const recent = { maxAgeMs: 1500 };
const queryTime = { maxAgeMs: 750, timeoutMs: 750 };
const valid = [1, 2, 3, 13, 14, 15];
const intercards = [2, 6, 10, 14];
const cardinalUnsafe = [-1, 0, 1, 4, 5, 11, 12];
const adjacentUnsafe = [-2, 0, 2, 3, 8, 13];

function unsafeDirections(position: Point2) {
  if (Math.round(position.x) === center.x && Math.round(position.y) === center.y) {
    return intercards;
  }
  const direction = bearingRadians(center, position);
  if (direction === undefined) {
    return [];
  }
  const index = directions16.indexOf(direction16(direction));
  const offsets = index % 4 === 0 ? cardinalUnsafe : adjacentUnsafe;
  return offsets.map((offset) => (index + offset + 16) % 16);
}

function blastWarning(blasts: State["blasts"]) {
  const unsafe = new Set(Object.values(blasts).flatMap(unsafeDirections));
  const safe = valid.filter((index) => !unsafe.has(index));
  const [only] = safe;
  const direction = only === undefined ? undefined : directions16[only];
  return callout(
    safe.length === 1 && direction !== undefined ? `blast.${direction}` : "avoidLineCleaves",
  );
}

export const miasmicBlasts = {
  id: "miasmic-blasts",
  eventKind: "StartsUsing",
  match: { abilityId: "8B49" },
  delayMs: 500,
  capture: ({ state, event, world }) => ({
    actor: world.actor(event.sourceId).reference,
    wave: state.blastWave,
  }),
  guard: ({ state, capture }) => state.blastWave === capture.wave,
  request: ({ capture, event, world }) =>
    hasCoordinate(event.x) && hasCoordinate(event.y)
      ? undefined
      : missingPositionRequest(world, [capture.actor], recent, queryTime),
  postRun: ({ state, capture, event, world, query }) => {
    if (capture.actor === null) {
      return { diagnostic: "insufficientEvidence" };
    }
    const position =
      hasCoordinate(event.x) && hasCoordinate(event.y)
        ? { x: event.x, y: event.y }
        : positionEvidence(world, capture.actor, recent, query);
    if (position === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const id = capture.actor.id;
    if (state.blasts[id] !== undefined) {
      return {};
    }
    const blasts = { ...state.blasts, [id]: position };
    return {
      state: { ...state, blasts },
      alerts: Object.keys(blasts).length === 3 ? [blastWarning(blasts)] : [],
    };
  },
} satisfies EncounterTrigger<State, BlastCapture>;

import {
  type ActorReference,
  type Direction8,
  type EncounterTrigger,
  type Point2,
  callout,
  missingPositionRequest,
  positionEvidence,
} from "$src/content/api";

export type State = {
  phase: "unknown" | "opening" | "later";
  stars: Record<string, { actor: ActorReference; safe: Direction8 }>;
};

type ActorCapture = { actor: ActorReference | null };

const boss = "The Endsinger";
const currentPosition = { maxAgeMs: 1500 };
const queryTiming = { maxAgeMs: 750, timeoutMs: 750 };
const arena = 100;

function safeAcrossFromStar({ x, y }: Point2): Direction8 {
  if (y < arena) {
    return x < arena ? "SE" : "SW";
  }
  return x < arena ? "NE" : "NW";
}

function interstellarSafePair({ x, y }: Point2) {
  if (x === arena) {
    return y === arena ? undefined : { first: "E", second: "W" };
  }
  if (y === arena) {
    return { first: "N", second: "S" };
  }
  const west = x < arena;
  const north = y < arena;
  return west === north ? { first: "NE", second: "SW" } : { first: "NW", second: "SE" };
}

export const doomedStars = {
  id: "doomed-stars",
  eventKind: "StartsUsing",
  match: { abilityId: ["662E", "6634"], source: "Doomed Stars" },
  delayMs: 500,
  capture: ({ event, world }) => ({ actor: world.actor(event.sourceId).reference }),
  request: ({ capture, world }) =>
    missingPositionRequest(world, [capture.actor], currentPosition, queryTiming),
  postRun: ({ capture, world, state, query }) => {
    const { actor } = capture;
    const position = positionEvidence(world, actor, currentPosition, query);
    if (actor === null || position === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    const safe = safeAcrossFromStar(position);
    return {
      state: { ...state, stars: { ...state.stars, [actor.id]: { actor, safe } } },
      alerts: [callout(`global.direction.${safe}`)],
    };
  },
} satisfies EncounterTrigger<State, ActorCapture>;

export const fatalismTether = {
  id: "fatalism-tether",
  eventKind: "Tether",
  match: { id: "00A6", source: boss },
  capture: ({ event, world }) => ({ actor: world.actor(event.targetId).reference }),
  delayMs: 10000,
  postRun: ({ capture, world, state }) => {
    const { actor } = capture;
    if (actor === null || !world.actor(actor.id).matchesReference(actor)) {
      return { diagnostic: "insufficientEvidence" };
    }
    const star = state.stars[actor.id];
    if (star === undefined || star.actor.generation !== actor.generation) {
      return { diagnostic: "insufficientEvidence" };
    }
    return { alerts: [callout(`global.direction.${star.safe}`)] };
  },
} satisfies EncounterTrigger<State, ActorCapture>;

export const interstellar = {
  id: "interstellar",
  eventKind: "NameToggle",
  match: { toggle: "00", name: boss },
  condition: ({ state }) => state.phase === "opening",
  guard: ({ state }) => state.phase === "opening",
  capture: ({ world, event }) => ({ actor: world.actor(event.id).reference }),
  delayMs: 4000,
  request: ({ capture, world }) =>
    missingPositionRequest(world, [capture.actor], currentPosition, queryTiming),
  postRun: ({ capture, world, query }) => {
    const position = positionEvidence(world, capture.actor, currentPosition, query);
    const values = position === undefined ? undefined : interstellarSafePair(position);
    return values === undefined
      ? { diagnostic: "insufficientEvidence" }
      : { alerts: [callout("safePair", { values, speechKey: "safePairSpeech" })] };
  },
} satisfies EncounterTrigger<State, ActorCapture>;

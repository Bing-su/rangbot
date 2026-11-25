import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  callout,
} from "$src/content/api";

import type { ReapingDirection, State } from "./state";

const reapingMarkers = ["025C", "025D", "025E", "025F"] as const;
const reapingDirection = new Map<string, ReapingDirection>([
  ["025C", "out"],
  ["025D", "in"],
  ["025E", "middle"],
  ["025F", "sides"],
]);

const cropCounts = ["3B8", "3B9", "3BA", "3BB"] as const;
const cropMatch = { effectId: "808", count: cropCounts } as const;

function cropReferences(cropActors: State["cropActors"]): ActorReference[] {
  const actors = cropCounts.flatMap((count) => cropActors[count] ?? []);
  return actors.length === 4 && new Set(actors.map(({ id }) => id)).size === 4 ? actors : [];
}

const cropOrder = {
  id: "crop-order",
  eventKind: "GainsEffect",
  match: cropMatch,
  condition: ({ state }) => cropReferences(state.cropActors).length === 4,
  capture: ({ state }) => ({ actors: cropReferences(state.cropActors) }),
  suppressMs: 60000,
  request: ({ capture, nowMs }) => ({
    actorIds: capture.actors.map(({ id }) => id),
    notBeforeMs: nowMs,
    maxAgeMs: 1000,
    timeoutMs: 1000,
  }),
  postRun: ({ capture, state, world, query }) => {
    if (query?.kind !== "positions" || state.reapingDirections.length !== 4) {
      return { diagnostic: "insufficientEvidence" };
    }
    const heights = capture.actors.map((actor) =>
      world.actor(actor.id).matchesReference(actor)
        ? query.positions.find(({ actorId }) => actorId === actor.id)?.z
        : undefined,
    );
    const low = heights.filter((z) => z !== undefined && z < 5);
    if (heights.includes(undefined) || low.length !== 1) {
      return { diagnostic: "insufficientEvidence" };
    }
    const offset = heights.indexOf(low[0]);
    const directions = state.reapingDirections;
    return {
      state: { ...state, cropOrder: [...directions, ...directions].slice(offset, offset + 4) },
    };
  },
} satisfies EncounterTrigger<State, { actors: ActorReference[] }>;

const reapingTriggers = [
  {
    id: "soul-reaping-cast",
    eventKind: "StartsUsing",
    match: { abilityId: ["AE0C", "AE14"] },
    updateState: ({ state }) => ({ ...state, reapingCasts: state.reapingCasts + 1 }),
  },
  {
    id: "soul-reaping-marker",
    eventKind: "headMarker",
    match: { markerId: reapingMarkers },
    postRun: ({ state, event }) => {
      const direction = reapingDirection.get(event.markerId);
      if (direction === undefined) {
        return {};
      }
      const reapingDirections = [...state.reapingDirections, direction];
      const first = reapingDirections[0] ?? direction;
      const next = { ...state, reapingDirections };
      if (state.reapingCasts === 1) {
        return { state: next, alerts: [callout("reaping." + first, { severity: "info" })] };
      }
      if (state.reapingCasts === 2) {
        return {
          state: next,
          alerts: [callout("reapingStored", { severity: "info", values: { direction: first } })],
        };
      }
      return { state: next };
    },
  },
  {
    id: "twofold-fourfold-blight",
    eventKind: "StartsUsing",
    match: { abilityId: ["AE0D", "AE0E"] },
    postRun: ({ state, event }) => ({
      state: { ...state, reapingDirections: [] },
      alerts: [
        callout("reapingBlight", {
          severity: "info",
          values: {
            direction: state.reapingDirections[0] ?? "unknown",
            stack: event.abilityId === "AE0D" ? "healers" : "partners",
          },
        }),
      ],
    }),
  },
  {
    id: "crop-actors",
    eventKind: "GainsEffect",
    match: cropMatch,
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.targetId).reference;
      return actor === null
        ? state
        : { ...state, cropActors: { ...state.cropActors, [event.count]: actor } };
    },
  },
  cropOrder,
  {
    id: "second-fourth-season",
    eventKind: "StartsUsing",
    match: { abilityId: ["B06F", "B070"] },
    postRun: ({ state, event }) => {
      const [first, second, third, fourth] = state.cropOrder;
      const next = { ...state, cropActors: {}, cropOrder: [], reapingDirections: [] };
      if (
        first === undefined ||
        second === undefined ||
        third === undefined ||
        fourth === undefined
      ) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [
          callout("cropOrder", {
            durationMs: 18000,
            severity: "info",
            values: {
              first,
              second,
              third,
              fourth,
              stack: event.abilityId === "B06F" ? "healers" : "partners",
            },
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;

export { reapingTriggers };

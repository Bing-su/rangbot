import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  actionExecutionKey,
  callout,
  hasCoordinate,
  positionEvidence,
} from "$src/content/api";

import { type State, source } from "./state";

const quadrants = ["NW", "NE", "SE", "SW"] as const;
type Quadrant = (typeof quadrants)[number];
const expectedSafe = [2, 2, 1, 1] as const;
const raySpells = ["7703", "7704", "7705", "7706"] as const;

export type RubyStone = { actor: ActorReference; wave: number };

function quadrant({ x, y }: Point2): Quadrant {
  if (x > 100) {
    return y < 100 ? "NE" : "SE";
  }
  return y < 100 ? "NW" : "SW";
}

function rubyOne(stones: readonly Point2[]) {
  const magic = new Set<Quadrant>();
  const poison = new Set<Quadrant>();
  for (const stone of stones) {
    // Poison is four yalms from center on both axes. Only magic stones rule out a quadrant.
    const { x, y } = stone;
    const isPoison = Math.abs(x - 100) < 5 && Math.abs(y - 100) < 5;
    (isPoison ? poison : magic).add(quadrant(stone));
  }
  const [safe, other] = quadrants.filter((dir) => !magic.has(dir));
  if (safe === undefined || other !== undefined) {
    return undefined;
  }
  const key = poison.has(safe) ? "safeCorner" : "safeQuadrant";
  return callout(key, { severity: "info", values: { dir: safe } });
}

const cluster = {
  id: "topaz-cluster",
  eventKind: "ActionEffect",
  match: { abilityId: "7702", source },
  condition: ({ state, event }) => state.clusterAction !== actionExecutionKey(event),
  updateState: ({ state, event }) => ({ ...state, clusterAction: actionExecutionKey(event) }),
  capture: ({ state, nowMs }) => ({ stones: state.cluster, notBeforeMs: nowMs }),
  request: ({ capture }) =>
    capture.stones.length === 0
      ? undefined
      : {
          actorIds: capture.stones.map(({ actor }) => actor.id),
          notBeforeMs: capture.notBeforeMs,
          maxAgeMs: 500,
          timeoutMs: 500,
        },
  postRun: ({ state, capture, query, world }) => {
    const next = { ...state, cluster: [] };
    const safe = expectedSafe.map((count, wave) => {
      const stones = capture.stones.filter((stone) => stone.wave === wave);
      const blocked = new Set<Quadrant>();
      for (const { actor } of stones) {
        const position = positionEvidence(
          world,
          actor,
          { maxAgeMs: 500, notBeforeMs: capture.notBeforeMs },
          query,
        );
        if (position === undefined) {
          return undefined;
        }
        blocked.add(quadrant(position));
      }
      const remaining = quadrants.filter((dir) => !blocked.has(dir));
      if (remaining.length !== count) {
        return undefined;
      }
      return remaining.find((dir) => dir === "SE" || dir === "SW") ?? remaining[0];
    });
    const [first, second, third, fourth] = safe;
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
        callout("topazRoute", {
          severity: "info",
          durationMs: 12000,
          values: { first, second, third, fourth },
        }),
      ],
    };
  },
} satisfies EncounterTrigger<State, { stones: readonly RubyStone[]; notBeforeMs: number }>;

export const topazTriggers = [
  {
    id: "ruby-one-collect",
    eventKind: "ActionEffect",
    match: { abilityId: "76FE", source },
    condition: ({ state }) => !state.rubyOneDone,
    updateState: ({ state, event }) => {
      const { x, y } = event.targetSnapshot;
      if (!hasCoordinate(x) || !hasCoordinate(y)) {
        return state;
      }
      return { ...state, rubyOneStones: [...state.rubyOneStones, { x, y }] };
    },
  },
  {
    id: "ruby-one",
    eventKind: "ActionEffect",
    match: { abilityId: "76FE", source },
    condition: ({ state }) => !state.rubyOneDone,
    delayMs: 300,
    task: { policy: "keepPending" },
    postRun: ({ state }) => {
      const alert = rubyOne(state.rubyOneStones);
      return {
        state: { ...state, rubyOneDone: true, rubyOneStones: [] },
        ...(alert === undefined ? { diagnostic: "insufficientEvidence" } : { alerts: [alert] }),
      };
    },
  },
  {
    id: "topaz-ray",
    eventKind: "StartsUsing",
    match: { abilityId: raySpells, source },
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.sourceId).reference;
      const wave = raySpells.findIndex((spell) => spell === event.abilityId);
      if (actor === null || wave < 0) {
        return state;
      }
      const others = state.cluster.filter((stone) => stone.actor.id !== actor.id);
      return { ...state, cluster: [...others, { actor, wave }] };
    },
  },
  cluster,
] satisfies EncounterTriggers<State>;

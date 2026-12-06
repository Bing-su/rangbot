import {
  type ActorReference,
  type RuleContext,
  bearingRadians,
  callout,
  direction8,
  directions8,
  hasCoordinate,
  positionEvidence,
} from "$src/content/api";

import type { Settings, Trigger } from "./settings";
import {
  type Orb,
  type OrbEffect,
  type PartyFormation,
  type Pole,
  type State,
  athena,
} from "./state";

const orbIds = ["16176", "16177", "16178", "16179", "16180"] as const;
const orbEffects = new Map<string, OrbEffect>([
  ["16176", "destination"],
  ["16177", "out"],
  ["16178", "in"],
  ["16179", "protean"],
  ["16180", "partners"],
]);
const center = { x: 100, y: 100 };
const squaredDistance = (first: Orb, second: Orb) =>
  (first.x - second.x) ** 2 + (first.y - second.y) ** 2;
const formation = (orb: Orb): PartyFormation | undefined =>
  orb.effect === "protean" || orb.effect === "partners" ? orb.effect : undefined;
const poleOf = (orb: Orb): Pole => (orb.y > 100 ? "S" : "N");
const superchainOrb = { npcNameId: "12377", npcBaseId: orbIds };

function firstChain({ state }: RuleContext<"AddedCombatant", State, Settings>) {
  const orbs = state.chain.orbs.slice(0, 3);
  const destination = orbs.find((orb) => orb.effect === "destination");
  const proximity = orbs.find((orb) => orb.effect === "in" || orb.effect === "out");
  const party = orbs.map(formation).find((effect) => effect !== undefined);
  if (destination === undefined || proximity === undefined || party === undefined) {
    return {};
  }
  const bearing = bearingRadians(center, destination);
  return bearing === undefined
    ? {}
    : {
        alerts: [
          callout("chainOneFirst", {
            values: { direction: direction8(bearing), proximity: proximity.effect, party },
          }),
        ],
      };
}

function secondChain({ state }: RuleContext<"AddedCombatant", State, Settings>) {
  const first = state.chain.orbs.slice(0, 3).find((orb) => orb.effect === "destination");
  const orbs = state.chain.orbs.slice(3, 7);
  const [north, south] = orbs.filter((orb) => orb.effect === "destination");
  const inside = orbs.find((orb) => orb.effect === "in");
  const outside = orbs.find((orb) => orb.effect === "out");
  if (
    first === undefined ||
    north === undefined ||
    south === undefined ||
    inside === undefined ||
    outside === undefined
  ) {
    return {};
  }
  const difference = (dest: Orb) =>
    Math.abs(squaredDistance(dest, inside) - 561.3101) -
    Math.abs(squaredDistance(dest, outside) - 561.3101);
  if (difference(north) * difference(south) >= 0) {
    return {};
  }
  const start = bearingRadians(center, first);
  const next = bearingRadians(center, difference(north) < 0 ? north : south);
  if (start === undefined || next === undefined) {
    return {};
  }
  const rotation =
    (directions8.indexOf(direction8(next)) - directions8.indexOf(direction8(start)) + 8) % 8;
  if (rotation !== 2 && rotation !== 6) {
    return {};
  }
  return {
    alerts: [
      callout("chainOneSecond", {
        durationMs: 8000,
        values: {
          rotation: rotation === 2 ? "clock" : "counter",
          assignment: state.engrave2 ?? "unknown",
        },
      }),
    ],
  };
}

function finalChain({ state }: RuleContext<"AddedCombatant", State, Settings>) {
  const orbs = state.chain.orbs.slice(7, 10);
  const dest = orbs.find((orb) => orb.effect === "destination");
  const inside = orbs.find((orb) => orb.effect === "in");
  const outside = orbs.find((orb) => orb.effect === "out");
  if (dest === undefined || inside === undefined || outside === undefined) {
    return {};
  }
  const movement =
    squaredDistance(inside, dest) > squaredDistance(outside, dest) ? "inOut" : "outIn";
  return {
    alerts: [
      callout("chainOneThird", {
        durationMs: 5500,
        values: { movement, assignment: state.engrave2 ?? "unknown" },
      }),
    ],
  };
}

function twoARoutes(orbs: readonly Orb[]) {
  const points = orbs.filter((orb) => orb.effect === "destination");
  const north = points.find(({ y }) => y < 95);
  const south = points.find(({ y }) => y > 105);
  const moves = orbs.filter((orb) => formation(orb) !== undefined);
  if (north === undefined || south === undefined || moves.length !== 2) {
    return null;
  }
  const assignments = moves.flatMap((move) => [
    { dir: "N" as const, move, distance: squaredDistance(move, north) },
    { dir: "S" as const, move, distance: squaredDistance(move, south) },
  ]);
  const first = assignments.find(({ distance }) => distance < 100);
  const second = assignments.find(({ distance }) => distance > 1000);
  const party = second === undefined ? undefined : formation(second.move);
  return first === undefined || second === undefined || party === undefined
    ? null
    : { first: first.dir, second: second.dir, formation: party };
}

function twoBRays({ state, event }: RuleContext<"StartsUsing", State, Settings>) {
  const { secondTwoB } = state.chain;
  if (secondTwoB === null) {
    return { alerts: [callout("avoidLineCleaves")] };
  }
  if (!hasCoordinate(event.x)) {
    return {
      alerts: [callout("chainTwoBRay", { values: { party: secondTwoB.formation, lane: "avoid" } })],
    };
  }
  const x = Math.round(event.x);
  const outsideEast = x < 92 || (x > 100 && x <= 108);
  const outside = outsideEast === (secondTwoB.direction === "E");
  return {
    alerts: [
      callout("chainTwoBRay", {
        values: { party: secondTwoB.formation, lane: outside ? "outside" : "inside" },
      }),
    ],
  };
}

const tileFreshness = { maxAgeMs: 2000 };
const cols = ["NW", "NE", "SW", "SE"] as const;
const tileIds = new Set(cols.flatMap((dir) => [`inside${dir}`, `outside${dir}`]));
const sampleWarning = {
  id: "sample-warning",
  eventKind: "Tether",
  match: { id: "00E8", target: athena },
  condition: ({ state }) => state.phase === "superchain2b" && state.chain.tiles.length === 7,
  capture: ({ state, world }) => ({
    actors: state.chain.tiles.map((id) => world.actor(id).reference),
  }),
  delayMs: 1000,
  task: { policy: "keepPending", cancelOn: { triggerId: "athena-phase" } },
  request: ({ capture }) => ({
    actorIds: capture.actors.flatMap((ref) => (ref === null ? [] : [ref.id])),
    maxAgeMs: 2000,
    timeoutMs: 600,
  }),
  postRun: ({ world, capture, query }) => {
    const safe = new Set(tileIds);
    for (const ref of capture.actors) {
      const position = positionEvidence(world, ref, tileFreshness, query);
      if (position === undefined) {
        continue;
      }
      const east = position.x >= 100;
      const north = position.y < 100;
      const outer = position.y < 90 || position.y > 110;
      const direction = north ? "N" : "S";
      const side = east ? "E" : "W";
      safe.delete(`${outer ? "outside" : "inside"}${direction}${side}`);
    }
    const [tile] = safe;
    return { alerts: [callout(safe.size === 1 && tile !== undefined ? tile : "sampleAvoid")] };
  },
} satisfies Trigger<{ actors: readonly (ActorReference | null)[] }>;

const orbTriggers = [
  {
    id: "superchain-orbs",
    eventKind: "AddedCombatant",
    match: superchainOrb,
    condition: ({ state }) =>
      state.phase === "superchain1" ||
      state.phase === "superchain2a" ||
      state.phase === "superchain2b",
    updateState: ({ state, event, world }) => {
      const { x, y } = event;
      const effect = orbEffects.get(event.npcBaseId);
      const id = world.actor(event.id).id;
      if (effect === undefined || id === undefined || !hasCoordinate(x) || !hasCoordinate(y)) {
        return state;
      }
      if (state.chain.orbs.some((orb) => orb.id === id)) {
        return state;
      }
      return {
        ...state,
        chain: { ...state.chain, orbs: [...state.chain.orbs, { id, x, y, effect }] },
      };
    },
  },
  {
    id: "superchain-one-first",
    eventKind: "AddedCombatant",
    match: superchainOrb,
    condition: ({ state }) => state.phase === "superchain1" && state.chain.orbs.length === 3,
    suppressMs: 500,
    postRun: firstChain,
  },
  {
    id: "superchain-one-second",
    eventKind: "AddedCombatant",
    match: superchainOrb,
    condition: ({ state }) => state.phase === "superchain1" && state.chain.orbs.length === 7,
    delayMs: 4500,
    task: { policy: "keepPending", cancelOn: { triggerId: "athena-phase" } },
    postRun: secondChain,
  },
  {
    id: "superchain-one-third",
    eventKind: "AddedCombatant",
    match: superchainOrb,
    condition: ({ state }) => state.phase === "superchain1" && state.chain.orbs.length === 10,
    delayMs: 9100,
    task: { policy: "keepPending", cancelOn: { triggerId: "athena-phase" } },
    postRun: finalChain,
  },
  {
    id: "superchain-two-a",
    eventKind: "AddedCombatant",
    match: superchainOrb,
    condition: ({ state }) => state.phase === "superchain2a" && state.chain.orbs.length === 10,
    updateState: ({ state }) => ({
      ...state,
      chain: { ...state.chain, twoA: twoARoutes(state.chain.orbs) },
    }),
  },
  {
    id: "superchain-two-b-first",
    eventKind: "AddedCombatant",
    match: superchainOrb,
    condition: ({ state }) => state.phase === "superchain2b" && state.chain.orbs.length === 4,
    suppressMs: 500,
    postRun: ({ state }) => {
      const inside = state.chain.orbs.slice(0, 4).find((orb) => orb.effect === "in");
      if (inside === undefined) {
        return {};
      }
      const firstTwoB = poleOf(inside);
      return {
        state: { ...state, chain: { ...state.chain, firstTwoB } },
        alerts: [callout(`global.direction.${firstTwoB}`)],
      };
    },
  },
  {
    id: "superchain-two-b-second",
    eventKind: "AddedCombatant",
    match: superchainOrb,
    condition: ({ state }) => state.phase === "superchain2b" && state.chain.orbs.length === 8,
    delayMs: 4500,
    task: { policy: "keepPending", cancelOn: { triggerId: "athena-phase" } },
    postRun: ({ state }) => {
      const partyOrb = state.chain.orbs.slice(4, 8).find((orb) => formation(orb) !== undefined);
      const party = partyOrb === undefined ? undefined : formation(partyOrb);
      if (partyOrb === undefined || party === undefined) {
        return {};
      }
      const direction = partyOrb.x > 100 ? "E" : "W";
      const origin = state.chain.firstTwoB;
      const secondTwoB = { direction, formation: party } as const;
      const key = origin === null ? direction : `${direction}${origin}`;
      return {
        state: { ...state, chain: { ...state.chain, secondTwoB } },
        alerts: [callout("chainTwoBSecond", { durationMs: 8000, values: { key, party } })],
      };
    },
  },
  {
    id: "superchain-two-b-ray",
    eventKind: "StartsUsing",
    match: { abilityId: "82EE", source: "Anthropos" },
    condition: ({ state }) => state.paradeigma === 4,
    suppressMs: 1000,
    postRun: twoBRays,
  },
  {
    id: "superchain-two-b-third",
    eventKind: "AddedCombatant",
    match: superchainOrb,
    condition: ({ state }) => state.phase === "superchain2b" && state.chain.orbs.length === 13,
    delayMs: 13600,
    task: { policy: "keepPending", cancelOn: { triggerId: "athena-phase" } },
    postRun: ({ state }) => {
      const orb = state.chain.orbs
        .slice(8, 13)
        .find((candidate) => formation(candidate) !== undefined);
      const party = orb === undefined ? undefined : formation(orb);
      if (orb === undefined || party === undefined) {
        return {};
      }
      const direction = poleOf(orb) === "N" ? "S" : "N";
      return {
        alerts: [callout("chainTwoBThird", { durationMs: 6000, values: { direction, party } })],
      };
    },
  },
  {
    id: "sample-tile",
    eventKind: "Tether",
    match: { id: "00E8", target: athena },
    condition: ({ state }) => state.phase === "superchain2b",
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.sourceId).id;
      if (id === undefined || state.chain.tiles.includes(id)) {
        return state;
      }
      return { ...state, chain: { ...state.chain, tiles: [...state.chain.tiles, id] } };
    },
  },
] satisfies readonly Trigger[];

export const superchainTriggers = [...orbTriggers, sampleWarning] as const;

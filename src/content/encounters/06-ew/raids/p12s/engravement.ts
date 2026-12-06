import {
  type ActorReference,
  type Point2,
  beforeEffectExpires,
  callout,
  hasCoordinate,
  intercardinals,
  isYou,
  positionEvidence,
  responses,
} from "$src/content/api";

import type { Trigger } from "./settings";
import { type GenesisColor, athena, newEngrave } from "./state";

const anthropos = "Anthropos";
const tetherIds = ["00E9", "00EA", "00FA", "00FB"] as const;
const towerEffects = ["DFB", "DFC"] as const;
const tiltEffects = ["DF8", "DF9"] as const;
const beamEffects = ["DFD", "DFE"] as const;
const theosEffects = ["DFF", "E00"] as const;
const colorOfTower = (effectId: string): GenesisColor => (effectId === "DFB" ? "light" : "dark");
const crystalColor = (id: string): GenesisColor =>
  id === "00E9" || id === "00FA" ? "light" : "dark";
const towerPositionAge = { maxAgeMs: 2000 };

type TowerResult = {
  quadrant: (typeof intercardinals)[number];
  clockwise: (typeof intercardinals)[number];
  edge: string;
};
type CloneEdge = "WNW" | "NNW" | "NNE" | "ENE" | "ESE" | "SSE" | "SSW" | "WSW";
const positions = new Map<CloneEdge, TowerResult>([
  ["WNW", { quadrant: "NE", clockwise: "SE", edge: "W" }],
  ["NNW", { quadrant: "SW", clockwise: "SW", edge: "N" }],
  ["NNE", { quadrant: "SE", clockwise: "SW", edge: "N" }],
  ["ENE", { quadrant: "NW", clockwise: "NW", edge: "E" }],
  ["ESE", { quadrant: "SW", clockwise: "NW", edge: "E" }],
  ["SSE", { quadrant: "NE", clockwise: "NE", edge: "S" }],
  ["SSW", { quadrant: "NW", clockwise: "NE", edge: "S" }],
  ["WSW", { quadrant: "SE", clockwise: "SE", edge: "W" }],
]);
const assignments = new Map<string, string>([
  ["DF8", "lightTilt"],
  ["DF9", "darkTilt"],
  ["DFB", "lightTower"],
  ["DFC", "darkTower"],
  ["DFD", "lightBeam"],
  ["DFE", "darkBeam"],
]);
const reminders = new Map<string, string>([
  ["DFB", "dropLightTower"],
  ["DFC", "dropDarkTower"],
  ["DFD", "soakDarkTower"],
  ["DFE", "soakLightTower"],
]);
type TowerCandidate = { actor: ActorReference | null; color: GenesisColor };
type TowerCapture = { clones: readonly TowerCandidate[] };

function cloneEdge({ x, y }: Point2): CloneEdge | undefined {
  if (x < 80 && y !== 100) {
    return y < 100 ? "WNW" : "WSW";
  }
  if (x > 120 && y !== 100) {
    return y < 100 ? "ENE" : "ESE";
  }
  if (y < 80 && x !== 100) {
    return x < 100 ? "NNW" : "NNE";
  }
  if (y > 120 && x !== 100) {
    return x < 100 ? "SSW" : "SSE";
  }
  return undefined;
}

function findTowers(
  clones: readonly TowerCandidate[],
  findDirection: (candidate: TowerCandidate) => CloneEdge | undefined,
  color: GenesisColor,
) {
  return clones
    .filter((candidate) => candidate.color !== color)
    .flatMap((candidate) => {
      const direction = findDirection(candidate);
      if (direction === undefined) {
        return [];
      }
      const tower = positions.get(direction);
      return tower === undefined ? [] : [tower];
    });
}

function selectTowers(
  towers: readonly TowerResult[],
  strategy: "clockwise" | "quadrant" | "tetherbase",
  dps: boolean,
) {
  const [first, second] = towers;
  if (first === undefined || second === undefined || towers.length !== 2) {
    return [];
  }
  if (strategy !== "tetherbase") {
    return [first[strategy], second[strategy]];
  }
  const priority = dps ? ["W", "S", "E"] : ["N", "E", "S"];
  for (const edge of priority) {
    const candidate = towers.find((tower) => tower.edge === edge);
    if (candidate !== undefined) {
      return [candidate.quadrant];
    }
  }
  return [];
}

const firstTower = {
  id: "engravement-one-tower",
  eventKind: "GainsEffect",
  match: { effectId: towerEffects },
  condition: ({ state, event, world }) =>
    state.engrave.round === 1 && world.player.matches(event.targetId),
  capture: ({ state, world }) => ({
    clones: Object.entries(state.engrave.crystals).map(([id, color]) => ({
      actor: world.actor(id).reference,
      color,
    })),
  }),
  request: ({ capture, context }) => {
    if (context.options.engravement1DropTower === "tower" || capture.clones.length !== 4) {
      return undefined;
    }
    const actorIds = capture.clones.flatMap(({ actor }) => (actor === null ? [] : [actor.id]));
    return { actorIds, maxAgeMs: 1000, timeoutMs: 500 };
  },
  task: { policy: "keepPending", cancelOn: { triggerId: "engrave-round" } },
  postRun: ({ capture, query, world, event, context }) => {
    const color = colorOfTower(event.effectId);
    const strategy = context.options.engravement1DropTower;
    const options = { durationMs: event.durationMs, values: { color } };
    if (strategy === "tower") {
      return { alerts: [callout("dropTowerColor", options)] };
    }
    const candidates = findTowers(
      capture.clones,
      ({ actor }) => {
        const position = positionEvidence(world, actor, towerPositionAge, query);
        return position === undefined ? undefined : cloneEdge(position);
      },
      color,
    );
    const [first, second] = selectTowers(candidates, strategy, world.player.isRole("dps"));
    if (first === undefined) {
      return { alerts: [callout("dropTowerColor", options)] };
    }
    const values = second === undefined ? { color, first } : { color, first, second };
    return {
      alerts: [
        callout(second === undefined ? "dropTowerOneSpot" : "dropTowerTwoSpots", {
          durationMs: event.durationMs,
          values,
        }),
      ],
    };
  },
} satisfies Trigger<TowerCapture>;

const engravement = [
  {
    id: "engrave-round",
    eventKind: "ActionExecution",
    match: { abilityId: "8305", source: athena },
    updateState: ({ state }) => {
      const next = newEngrave(state.engrave.round + 1);
      const engrave =
        state.engrave.round === 0 ? { ...next, crystals: state.engrave.crystals } : next;
      return { ...state, engrave };
    },
  },
  {
    id: "engrave-tether-source",
    eventKind: "Tether",
    match: { id: tetherIds, source: anthropos },
    condition: ({ state }) => state.engrave.round <= 1,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.sourceId).id;
      if (id === undefined) {
        return state;
      }
      const crystals = { ...state.engrave.crystals, [id]: crystalColor(event.id) };
      return { ...state, engrave: { ...state.engrave, crystals } };
    },
  },
  {
    id: "engrave-tower-target",
    eventKind: "GainsEffect",
    match: { effectId: towerEffects },
    condition: ({ state }) => state.engrave.round === 1 || state.engrave.round === 3,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined) {
        return state;
      }
      const towers = {
        ...state.engrave.towers,
        [id]: { name: event.target, color: colorOfTower(event.effectId) },
      };
      return { ...state, engrave: { ...state.engrave, towers } };
    },
  },
  {
    id: "engrave-beam",
    eventKind: "StartsUsing",
    match: { abilityId: ["82F1", "82F2"], source: anthropos },
    condition: (context) => context.state.engrave.round === 1 && isYou(context),
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "82F1" ? "lightBeam" : "darkBeam")],
    }),
  },
  {
    id: "engrave-tower-soak",
    eventKind: "GainsEffect",
    match: { effectId: tiltEffects },
    condition: ({ state, event, world }) =>
      state.engrave.round === 1 &&
      world.player.matches(event.targetId) &&
      world.player.id !== undefined &&
      state.engrave.towers[world.player.id] === undefined,
    suppressMs: 5000,
    postRun: ({ event }) => ({
      alerts: [callout(event.effectId === "DF8" ? "soakDarkTower" : "soakLightTower")],
    }),
  },
  {
    id: "engrave-two-assignment",
    eventKind: "GainsEffect",
    match: { effectId: [...tiltEffects, ...towerEffects, ...beamEffects] },
    condition: (context) => context.state.engrave.round === 2 && isYou(context),
    suppressMs: 30000,
    updateState: ({ state, event }) => ({
      ...state,
      engrave2: assignments.get(event.effectId) ?? null,
    }),
  },
  {
    id: "engrave-two-spread-reminder",
    eventKind: "GainsEffect",
    match: { effectId: "DFA" },
    condition: (context) => context.state.engrave.round === 2 && isYou(context),
    delayMs: 6500,
    task: { policy: "keepPending", cancelOn: { triggerId: "engrave-round" } },
    alert: callout("spreadLater", { severity: "info" }),
  },
  {
    id: "engrave-two-spread",
    eventKind: "GainsEffect",
    match: { effectId: "DFA" },
    condition: (context) => context.state.engrave.round === 2 && isYou(context),
    delayMs: beforeEffectExpires(4000),
    task: { policy: "keepPending", cancelOn: { triggerId: "engrave-round" } },
    response: responses.spread({ severity: "alert" }),
  },
  {
    id: "engrave-two-tower-reminder",
    eventKind: "GainsEffect",
    match: { effectId: [...towerEffects, ...beamEffects] },
    condition: (context) => context.state.engrave.round === 2 && isYou(context),
    delayMs: 16000,
    task: { policy: "keepPending", cancelOn: { triggerId: "engrave-round" } },
    postRun: ({ event }) => {
      const message = reminders.get(event.effectId);
      return message === undefined ? {} : { alerts: [callout(message)] };
    },
  },
  {
    id: "engrave-three-mark",
    eventKind: "GainsEffect",
    match: { effectId: theosEffects },
    condition: (context) => context.state.engrave.round === 3 && isYou(context),
    postRun: ({ event }) => ({
      alerts: [callout(event.effectId === "DFF" ? "crossOnYou" : "saltireOnYou")],
    }),
  },
  {
    id: "engrave-three-drop-mark",
    eventKind: "GainsEffect",
    match: { effectId: theosEffects },
    condition: (context) => context.state.engrave.round === 3 && isYou(context),
    delayMs: beforeEffectExpires(4000),
    postRun: ({ event }) => ({
      alerts: [callout(event.effectId === "DFF" ? "dropCross" : "dropSaltire")],
    }),
  },
  {
    id: "engrave-three-mark-bait",
    eventKind: "GainsEffect",
    match: { effectId: theosEffects },
    condition: (context) => context.state.engrave.round === 3 && isYou(context),
    delayMs: ({ event }) => event.durationMs,
    alert: callout("baitLineCleaves"),
  },
  {
    id: "engrave-three-tower",
    eventKind: "GainsEffect",
    match: { effectId: towerEffects },
    condition: (context) => context.state.engrave.round === 3 && isYou(context),
    delayMs: 300,
    postRun: ({ state, world, event }) => {
      const buddy = Object.entries(state.engrave.towers).find(([id]) => !world.player.matches(id));
      return {
        alerts: [
          callout("engravementTowerOnYou", {
            values: { color: colorOfTower(event.effectId), partner: buddy?.[1].name ?? "???" },
          }),
        ],
      };
    },
  },
  {
    id: "engrave-three-tower-tether",
    eventKind: "Tether",
    match: { id: tetherIds, source: anthropos },
    condition: (context) => context.state.engrave.round === 3 && isYou(context),
    suppressMs: 10000,
    postRun: ({ state }) => {
      const [tower] = Object.values(state.engrave.towers);
      return {
        alerts: [
          callout("engravementTowersLater", {
            severity: "info",
            values: { color: tower?.color ?? "unknown" },
          }),
        ],
      };
    },
  },
  {
    id: "engrave-three-tether-side",
    eventKind: "StartsUsing",
    match: { abilityId: ["82F1", "82F2"], source: anthropos },
    condition: ({ state }) => state.engrave.round === 3,
    updateState: ({ state, event }) => {
      const [tower] = Object.values(state.engrave.towers);
      const color = event.abilityId === "82F1" ? "light" : "dark";
      if (tower?.color !== color || !hasCoordinate(event.x)) {
        return state;
      }
      return { ...state, engrave: { ...state.engrave, tetherSide: event.x > 100 ? "W" : "E" } };
    },
  },
  {
    id: "engrave-three-drop-side",
    eventKind: "ActionEffect",
    match: { abilityId: "8312", source: athena },
    condition: ({ state, event, world }) =>
      state.engrave.round === 3 && world.player.matches(event.targetId),
    postRun: ({ state, event, world }) => {
      const tower =
        world.player.id === undefined ? undefined : state.engrave.towers[world.player.id];
      if (tower === undefined) {
        return {};
      }
      const x = event.targetSnapshot.x;
      const { tetherSide } = state.engrave;
      if (!hasCoordinate(x) || tetherSide === null) {
        return {
          alerts: [callout("dropTowerColor", { durationMs: 6000, values: { color: tower.color } })],
        };
      }
      const side = x > 100 ? "E" : "W";
      return {
        alerts: [
          callout("engravementDropSide", {
            durationMs: 6000,
            values: { color: tower.color, spot: side === tetherSide ? "corner" : "platform" },
          }),
        ],
      };
    },
  },
  {
    id: "engrave-three-soak-or-bait",
    eventKind: "GainsEffect",
    match: { effectId: tiltEffects },
    condition: (context) => context.state.engrave.round === 3 && isYou(context),
    suppressMs: 15000,
    postRun: ({ state, event, world }) => {
      const { towers } = state.engrave;
      const [tower] = Object.values(towers);
      if (
        world.player.id === undefined ||
        towers[world.player.id] !== undefined ||
        tower === undefined
      ) {
        return {};
      }
      const tilt = event.effectId === "DF8" ? "light" : "dark";
      const key = tilt === tower.color ? "baitLineCleaves" : "engravementSoakTower";
      return { alerts: [callout(key, { values: { color: tower.color } })] };
    },
  },
] satisfies readonly Trigger[];

export const engravementTriggers = [...engravement, firstTower] as const;

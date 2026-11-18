import {
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  callout,
  memoryNpcId,
  memoryPosition,
} from "$src/content/api";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";

import type { Platform, StatueCorner, TabletState } from "./state";

export const tablet = "Demon Tablet";
export const centerY = 379;
const meteorNpcId = 2014582;
const statueNpcId = 2014581;
const actorKinds = new Map<string, "meteor" | "statue">([
  [meteorNpcId.toString(16).toUpperCase(), "meteor"],
  [statueNpcId.toString(16).toUpperCase(), "statue"],
]);
const spawnWindowMs = 250;
export const evidenceDeadlineMs = 500;

export function platform(y: number): Platform | null {
  if (y === centerY) {
    return null;
  }
  return y < centerY ? "N" : "S";
}

function meteorPlatform(meteors: readonly Point2[]): Platform | null {
  const [meteor] = meteors;
  if (meteor === undefined || meteors.length !== 1 || Math.abs(meteor.x - 700) >= 1) {
    return null;
  }
  if (Math.abs(meteor.y - 349) < 1) {
    return "N";
  }
  return Math.abs(meteor.y - 409) < 1 ? "S" : null;
}

const frontRightStatues = [
  [688, 352],
  [712, 362.5],
  [688, 395.5],
  [712, 406],
];
const backLeftStatues = [
  [688, 362.5],
  [712, 370],
  [688, 388],
  [712, 395.5],
];
const near = ({ x, y }: Point2, [slotX, slotY]: readonly number[]) =>
  slotX !== undefined && slotY !== undefined && Math.abs(x - slotX) < 1 && Math.abs(y - slotY) < 1;

export function statueCorner(statue: Point2): StatueCorner | null {
  if (frontRightStatues.some((slot) => near(statue, slot))) {
    return "frontRight";
  }
  return backLeftStatues.some((slot) => near(statue, slot)) ? "backLeft" : null;
}

function statueLayout(statues: readonly Point2[]): StatueCorner | null {
  if (statues.length !== 4) {
    return null;
  }
  const corners = new Set<StatueCorner>();
  for (const statue of statues) {
    const corner = statueCorner(statue);
    if (corner !== null) {
      corners.add(corner);
    }
  }
  const [corner] = corners;
  return corners.size === 1 ? (corner ?? null) : null;
}

function recentSpawns(state: TabletState, npc: "meteor" | "statue", startedAt: number) {
  return Object.values(state.npcs).filter(
    (sample) => sample.npc === npc && sample.atMs >= startedAt - spawnWindowMs,
  );
}

export function meteorSide(state: TabletState, startedAt: number): Platform | null {
  const spawns = recentSpawns(state, "meteor", startedAt);
  return spawns.length === 0 ? state.meteorSide : meteorPlatform(spawns);
}

const findMeteor = {
  id: "tablet-meteor-position",
  eventKind: "StartsUsing",
  match: { source: tablet, abilityId: ["A2E4", "A2E5"] },
  capture: ({ nowMs }) => ({ startedAt: nowMs }),
  task: { key: () => "meteor", policy: "replace" },
  request: ({ nowMs, state }) =>
    meteorSide(state.tablet, nowMs) === null
      ? {
          bnpcId: meteorNpcId,
          notBeforeMs: Math.max(0, nowMs - spawnWindowMs),
          maxAgeMs: evidenceDeadlineMs + spawnWindowMs,
          timeoutMs: evidenceDeadlineMs,
        }
      : undefined,
  guard: ({ capture, state }) => capture.startedAt === state.tablet.cometeorAt,
  postRun: ({ query, state }) =>
    query?.kind === "positions"
      ? {
          state: {
            ...state,
            tablet: { ...state.tablet, meteorSide: meteorPlatform(query.positions) },
          },
        }
      : undefined,
} satisfies EncounterTrigger<State, { startedAt: number }>;

const findStatues = {
  id: "tablet-statue-position",
  eventKind: "StartsUsing",
  match: { source: tablet, abilityId: "A2E9" },
  updateState: ({ nowMs, state }) => ({
    ...state,
    tablet: { ...state.tablet, statueSummonAt: nowMs, statueCorner: null, towers: null },
  }),
  capture: ({ nowMs }) => ({ startedAt: nowMs }),
  task: { key: () => "statues", policy: "replace" },
  request: ({ nowMs, state }) =>
    statueLayout(recentSpawns(state.tablet, "statue", nowMs)) === null
      ? {
          bnpcId: statueNpcId,
          notBeforeMs: Math.max(0, nowMs - spawnWindowMs),
          maxAgeMs: evidenceDeadlineMs + spawnWindowMs,
          timeoutMs: evidenceDeadlineMs,
        }
      : undefined,
  guard: ({ capture, state }) => capture.startedAt === state.tablet.statueSummonAt,
  postRun: ({ query, state }) =>
    query?.kind === "positions"
      ? {
          state: {
            ...state,
            tablet: { ...state.tablet, statueCorner: statueLayout(query.positions) },
          },
        }
      : undefined,
} satisfies EncounterTrigger<State, { startedAt: number }>;

export const tabletPositionTriggers = [
  {
    id: "tablet-statue-and-meteor-spawn",
    eventKind: "CombatantMemory",
    match: { change: ["Add", "Remove"] },
    condition: ({ event, state }) =>
      Object.hasOwn(state.tablet.npcs, event.id.toUpperCase()) ||
      (event.change === "Add" && actorKinds.has(memoryNpcId(event) ?? "")),
    postRun: ({ event, state, nowMs }) => {
      const npcs = state.tablet.npcs;
      const id = event.id.toUpperCase();
      const kind = event.change === "Add" ? actorKinds.get(memoryNpcId(event) ?? "") : undefined;
      const position = kind === undefined ? undefined : memoryPosition(event);
      if (kind === undefined || position === undefined) {
        const remaining = Object.fromEntries(Object.entries(npcs).filter(([key]) => key !== id));
        return { state: { ...state, tablet: { ...state.tablet, npcs: remaining } } };
      }
      return {
        state: {
          ...state,
          tablet: {
            ...state.tablet,
            npcs: { ...npcs, [id]: { ...position, npc: kind, atMs: nowMs } },
          },
        },
      };
    },
  },
  findMeteor,
  findStatues,
  {
    id: "tablet-statue-corner",
    eventKind: "StartsUsing",
    match: { source: tablet, abilityId: "A2E9" },
    delayMs: evidenceDeadlineMs,
    postRun: ({ state, nowMs }) => {
      const spawns = recentSpawns(state.tablet, "statue", nowMs - evidenceDeadlineMs);
      const corner = spawns.length === 4 ? statueLayout(spawns) : state.tablet.statueCorner;
      if (corner === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        state: { ...state, tablet: { ...state.tablet, statueCorner: corner } },
        alerts: [callout(corner + "Later", { severity: "info", durationMs: 21000 })],
      };
    },
  },
] satisfies EncounterTriggers<State>;

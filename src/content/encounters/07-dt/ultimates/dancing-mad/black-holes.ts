import {
  type ActorReference,
  type EncounterTrigger,
  type Point2,
  type RuleContext,
  bearingRadians,
  callout,
  cardinals,
  direction8,
  headingBearingRadians,
  memoryNpcId,
  memoryPosition,
  positionEvidence,
  rotate8,
} from "$src/content/api";

import {
  type BlackHoleOptions,
  blackHoleAssignment,
  clockwiseHoles,
} from "./black-hole-assignments";
import { endKefkaPhase, exdeath, inP3, kefka } from "./phase";
import type { Triggers } from "./settings";
import type { BlackHoles, HoleDirection, State } from "./state";

const hole = "Black Hole";
const center = { x: 100, y: 100 };
const pulseTimes = [29400, 36500, 59900, 65000, 70100, 94200, 99300, 104400, 127800, 134900];
const tetherCounts = new Map<number, number>([
  [1, 1],
  [2, 2],
  [3, 3],
  [6, 3],
  [9, 2],
  [10, 1],
]);
type World = RuleContext["world"];

function roundAt(holes: BlackHoles, nowMs: number): number | undefined {
  if (holes.maxAtMs === null) {
    return undefined;
  }
  const elapsed = nowMs - holes.maxAtMs - 450;
  return Math.max(holes.nextRound, pulseTimes.filter((time) => time <= elapsed).length + 1);
}

function recordPosition(state: State, world: World, id: string, point: Point2 | undefined): State {
  const actor = world.actor(id).reference;
  const bearing = point === undefined ? undefined : bearingRadians(center, point);
  if (actor === null || bearing === undefined) {
    return state;
  }
  const direction = cardinals[Math.round(bearing / (Math.PI / 2)) % 4];
  if (direction === undefined) {
    return state;
  }
  const holes = state.blackHoles;
  return {
    ...state,
    blackHoles: {
      ...holes,
      positions: { ...holes.positions, [actor.id]: { actor, direction } },
    },
  };
}

function recordTether(state: State, world: World, id: string, nowMs: number): State {
  const holes = state.blackHoles;
  const round = roundAt(holes, nowMs);
  const actor = world.actor(id).id;
  if (
    actor === undefined ||
    round === undefined ||
    tetherCounts.get(round) === undefined ||
    holes.announced === round ||
    holes.tethers[actor] === round
  ) {
    return state;
  }
  return { ...state, blackHoles: { ...holes, tethers: { ...holes.tethers, [actor]: round } } };
}

function tetherDirections(holes: BlackHoles, world: World, round: number): HoleDirection[] {
  const observed = new Set<HoleDirection>();
  for (const [id, tetherRound] of Object.entries(holes.tethers)) {
    const position = holes.positions[id];
    if (
      tetherRound === round &&
      position !== undefined &&
      world.actor(id).matchesReference(position.actor)
    ) {
      observed.add(position.direction);
    }
  }
  return clockwiseHoles(observed, holes.kefkaSide);
}

function genericTethers(
  round: number,
  dir1: string,
  dir2: string | undefined,
  dir3: string | undefined,
) {
  if (dir2 === undefined) {
    return callout("blackHoleOne", { severity: "info", values: { round, dir1 } });
  }
  return dir3 === undefined
    ? callout("blackHoleTwo", { severity: "info", values: { round, dir1, dir2 } })
    : callout("blackHoleThree", { severity: "info", values: { round, dir1, dir2, dir3 } });
}

function tetherPreview(state: State, world: World, nowMs: number, options: BlackHoleOptions) {
  const holes = state.blackHoles;
  const round = roundAt(holes, nowMs);
  if (round === undefined || holes.announced === round || tetherCounts.get(round) === undefined) {
    return undefined;
  }
  const directions = tetherDirections(holes, world, round);
  if (
    tetherCounts.get(round) !== directions.length &&
    (tetherCounts.get(round) !== 1 || !Object.values(holes.tethers).includes(round))
  ) {
    return undefined;
  }
  const [dir1 = "Unknown", dir2, dir3] = directions;
  const alert =
    blackHoleAssignment(state, world, round, directions, options) ??
    genericTethers(round, dir1, dir2, dir3);
  return { state: { ...state, blackHoles: { ...holes, announced: round } }, alerts: [alert] };
}

export const blackHoleTriggers: Triggers = [
  {
    id: "black-hole-max-cast",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BAE5" },
    condition: inP3,
    updateState: ({ state, event, world }) => ({
      ...state,
      blackHoles: { ...state.blackHoles, kefka: world.actor(event.sourceId).reference },
    }),
  },
  {
    id: "black-hole-max-hit",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: "BAE5" },
    condition: ({ state }) => inP3({ state }) && state.blackHoles.maxAtMs === null,
    updateState: ({ state, event, world, nowMs }) => ({
      ...state,
      blackHoles: {
        ...state.blackHoles,
        maxAtMs: nowMs,
        kefka: world.actor(event.sourceId).reference,
      },
    }),
  },
  {
    id: "black-hole-opening-clock-recovery",
    eventKind: "ActionEffect",
    match: { source: exdeath, abilityId: "BAFB" },
    condition: ({ state }) => inP3({ state }) && state.blackHoles.maxAtMs === null,
    updateState: ({ state, nowMs }) => ({
      ...state,
      blackHoles: { ...state.blackHoles, maxAtMs: nowMs - 22200 },
    }),
  },
  {
    id: "black-hole-positions",
    eventKind: "AddedCombatant",
    match: { name: hole },
    condition: inP3,
    updateState: ({ state, event, world }) =>
      recordPosition(
        state,
        world,
        event.id,
        event.x === "" || event.y === "" ? undefined : { x: event.x, y: event.y },
      ),
  },
  {
    id: "black-hole-memory-positions",
    eventKind: "CombatantMemory",
    condition: ({ state, event }) =>
      inP3({ state }) && event.change === "Add" && memoryNpcId(event) === "4C38",
    updateState: ({ state, event, world }) =>
      recordPosition(state, world, event.id, memoryPosition(event)),
  },
  {
    id: "black-hole-spawn-tether",
    eventKind: "SpawnNpcExtra",
    match: { tetherId: "0054" },
    condition: inP3,
    updateState: ({ state, event, world, nowMs }) => recordTether(state, world, event.id, nowMs),
    delayMs: 100,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, nowMs, context }) =>
      tetherPreview(state, world, nowMs, context.options),
  },
  {
    id: "black-hole-network-tether",
    eventKind: "Tether",
    match: { id: "0054" },
    condition: inP3,
    updateState: ({ state, event, world, nowMs }) =>
      recordTether(state, world, event.sourceId, nowMs),
    delayMs: ({ state, nowMs }) => (roundAt(state.blackHoles, nowMs) === 2 ? 0 : 100),
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, nowMs, context }) =>
      tetherPreview(state, world, nowMs, context.options),
  },
  {
    id: "black-hole-nothingness",
    eventKind: "ActionEffect",
    match: { source: hole, abilityId: "BAFC" },
    condition: inP3,
    suppressMs: 1000,
    postRun: ({ state, nowMs, world, context }) => {
      const holes = state.blackHoles;
      if (holes.maxAtMs === null) {
        return undefined;
      }
      const elapsed = nowMs - holes.maxAtMs;
      const observed = pulseTimes.findIndex((time) => Math.abs(time - elapsed) < 2000) + 1;
      if (observed < holes.nextRound) {
        return undefined;
      }
      const round = observed + 1;
      if (round === 11) {
        const dir = holes.kefkaSide;
        const options = { severity: "info", durationMs: 8600 } as const;
        const alert =
          dir === null
            ? callout("blackHoleBaitPuddles", options)
            : callout("blackHoleBaitPuddlesAt", { ...options, values: { dir } });
        return { state: { ...state, blackHoles: { ...holes, nextRound: round } }, alerts: [alert] };
      }
      const layout = round < 6 ? 3 : 6;
      const alerts =
        round === 4 || round === 5 || round === 7 || round === 8
          ? [
              blackHoleAssignment(
                state,
                world,
                round,
                tetherDirections(holes, world, layout),
                context.options,
              ) ?? callout("blackHolePulse", { severity: "info", values: { round } }),
            ]
          : [];
      return { state: { ...state, blackHoles: { ...holes, nextRound: round } }, alerts };
    },
  },
  {
    id: "black-hole-kefka-teleport",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: "1E44" },
    condition: ({ state, world, event }) =>
      inP3({ state }) && world.actor(event.id).matchesReference(state.blackHoles.kefka),
    capture: ({ state }) => ({ kefka: state.blackHoles.kefka }),
    delayMs: 100,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, capture, world, nowMs }) => {
      const holes = state.blackHoles;
      const facing = positionEvidence(world, capture.kefka, { maxAgeMs: 900, required: "heading" });
      const dir =
        facing === undefined ? null : rotate8(direction8(headingBearingRadians(facing.heading)), 4);
      const atWhiteHole = roundAt(holes, nowMs) === 9;
      const whiteHole = atWhiteHole && !holes.whiteHoleAnnounced;
      const next = {
        ...state,
        blackHoles: {
          ...holes,
          kefkaSide: dir,
          whiteHoleAnnounced: holes.whiteHoleAnnounced || whiteHole,
        },
      };
      if (whiteHole) {
        const alert =
          dir === null
            ? callout("whiteHoleHeal", { durationMs: 9100 })
            : callout("whiteHoleHealKefka", { durationMs: 9100, values: { dir } });
        return { state: next, alerts: [alert] };
      }
      return {
        state: next,
        alerts:
          dir === null || atWhiteHole
            ? []
            : [
                callout("blackHoleKefkaSide", {
                  severity: "info",
                  values: { dir },
                }),
              ],
      };
    },
  } satisfies EncounterTrigger<State, { kefka: ActorReference | null }>,
  {
    id: "white-hole-cast-fallback",
    eventKind: "StartsUsing",
    match: { abilityId: "BD66" },
    condition: ({ state }) => inP3({ state }) && !state.blackHoles.whiteHoleAnnounced,
    updateState: ({ state }) => ({
      ...state,
      blackHoles: { ...state.blackHoles, whiteHoleAnnounced: true },
    }),
    alert: callout("whiteHoleHeal"),
  },
  {
    id: "look-upon-me-and-despair",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: ["BAEC", "BAED"] },
    alert: callout("lookUponOutOfMiddle"),
  },
];

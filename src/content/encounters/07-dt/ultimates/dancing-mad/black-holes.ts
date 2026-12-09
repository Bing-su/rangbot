import {
  type ActorReference,
  type EncounterTrigger,
  type Point2,
  type RuleContext,
  bearingRadians,
  callout,
  direction4,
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
const tetherCounts = new Map<number, number>([
  [1, 1],
  [2, 2],
  [3, 3],
  [6, 3],
  [9, 2],
  [10, 1],
]);
type World = RuleContext["world"];

function recordPosition(state: State, world: World, id: string, point: Point2 | undefined): State {
  const actor = world.actor(id).reference;
  const bearing = point === undefined ? undefined : bearingRadians(center, point);
  if (actor === null || bearing === undefined) {
    return state;
  }
  const direction = direction4(bearing);
  const holes = state.blackHoles;
  return {
    ...state,
    blackHoles: {
      ...holes,
      positions: { ...holes.positions, [actor.id]: { actor, direction } },
    },
  };
}

function recordTether(state: State, world: World, id: string): State {
  const holes = state.blackHoles;
  const round = holes.nextRound;
  const actor = world.actor(id).id;
  if (
    actor === undefined ||
    round === null ||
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

function tetherPreview(state: State, world: World, options: BlackHoleOptions) {
  const holes = state.blackHoles;
  const round = holes.nextRound;
  if (round === null || holes.announced === round || tetherCounts.get(round) === undefined) {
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
    condition: ({ state }) => inP3({ state }) && state.blackHoles.nextRound === null,
    updateState: ({ state, event, world }) => ({
      ...state,
      blackHoles: {
        ...state.blackHoles,
        nextRound: 1,
        kefka: world.actor(event.sourceId).reference,
      },
    }),
  },
  {
    id: "black-hole-opening",
    eventKind: "ActionEffect",
    match: { source: exdeath, abilityId: "BAFB" },
    condition: ({ state }) => inP3({ state }) && !state.blackHoles.openingCastSeen,
    updateState: ({ state }) => ({
      ...state,
      blackHoles: {
        ...state.blackHoles,
        openingCastSeen: true,
        nextRound: state.blackHoles.nextRound ?? 1,
      },
    }),
  },
  {
    id: "black-hole-first-triple-checkpoint",
    eventKind: "ActionExecution",
    match: { source: kefka, abilityId: "BAE9" },
    // The slap after the opening pair resolves leads into the first triple.
    condition: ({ state }) =>
      inP3({ state }) &&
      state.blackHoles.openingCastSeen &&
      state.blackHoles.announced === 2 &&
      state.blackHoles.nextRound === 2,
    updateState: ({ state }) => ({
      ...state,
      blackHoles: { ...state.blackHoles, nextRound: 3 },
    }),
  },
  {
    id: "black-hole-second-triple-checkpoint",
    eventKind: "ActionExecution",
    match: { source: kefka, abilityId: "C4BA" },
    condition: ({ state }) => inP3({ state }) && (state.blackHoles.nextRound ?? 0) < 6,
    updateState: ({ state }) => ({
      ...state,
      blackHoles: { ...state.blackHoles, nextRound: 6 },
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
    updateState: ({ state, event, world }) => recordTether(state, world, event.id),
    delayMs: 100,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, context }) => tetherPreview(state, world, context.options),
  },
  {
    id: "black-hole-network-tether",
    eventKind: "Tether",
    match: { id: "0054" },
    condition: inP3,
    updateState: ({ state, event, world }) => recordTether(state, world, event.sourceId),
    delayMs: ({ state }) => (state.blackHoles.nextRound === 2 ? 0 : 100),
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, context }) => tetherPreview(state, world, context.options),
  },
  {
    id: "black-hole-nothingness",
    eventKind: "ActionEffect",
    match: { source: hole, abilityId: "BAFC" },
    condition: inP3,
    suppressMs: 1000,
    postRun: ({ state, world, context }) => {
      const holes = state.blackHoles;
      if (holes.nextRound === null || holes.nextRound > 10) {
        return undefined;
      }
      const round = holes.nextRound + 1;
      const next = {
        ...state,
        blackHoles: { ...holes, nextRound: round },
      };
      if (round === 11) {
        const dir = holes.kefkaSide;
        const options = { severity: "info", durationMs: 8600 } as const;
        const alert =
          dir === null
            ? callout("blackHoleBaitPuddles", options)
            : callout("blackHoleBaitPuddlesAt", { ...options, values: { dir } });
        return { state: next, alerts: [alert] };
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
      return { state: next, alerts };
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
    postRun: ({ state, capture, world }) => {
      const holes = state.blackHoles;
      const facing = positionEvidence(world, capture.kefka, { maxAgeMs: 900, required: "heading" });
      const dir =
        facing === undefined ? null : rotate8(direction8(headingBearingRadians(facing.heading)), 4);
      const atWhiteHole = holes.nextRound === 9;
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
    match: { source: exdeath, abilityId: "BD66" },
    condition: inP3,
    postRun: ({ state }) => {
      const holes = state.blackHoles;
      return {
        state: {
          ...state,
          blackHoles: {
            ...holes,
            whiteHoleAnnounced: true,
            nextRound: Math.max(holes.nextRound ?? 0, 9),
          },
        },
        alerts: holes.whiteHoleAnnounced ? [] : [callout("whiteHoleHeal")],
      };
    },
  },
  {
    id: "look-upon-me-and-despair",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: ["BAEC", "BAED"] },
    alert: callout("lookUponOutOfMiddle"),
  },
];

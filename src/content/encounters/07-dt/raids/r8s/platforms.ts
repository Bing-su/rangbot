import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  type RuleContext,
  callout,
  direction16,
  headingBearingRadians,
  positionEvidence,
  rotate16,
} from "$src/content/api";
import type { PositionOutcome } from "$src/engine/input/position-query";

import type { State } from "./state";

const info = { severity: "info" } as const;
const boss = "Howling Blade";
const fang = "Gleaming Fang";
const beamSignal = { category: "0197", param1: "11D3" };
const cancelCircuit = { triggerId: ["phase", "phase-two", "circuit-end"] };
const fangPlatforms = [
  { minX: 95, maxX: 105, minY: 125, maxY: Infinity, middleX: 100, rightAbove: false },
  { minX: 72, maxX: 77, minY: 103, maxY: 113, middleX: 75, rightAbove: false },
  { minX: 80, maxX: 89, minY: 75, maxY: 82, middleX: 85, rightAbove: true },
  { minX: 111, maxX: 120, minY: 75, maxY: 82, middleX: 115, rightAbove: true },
  { minX: 122, maxX: 128, minY: 103, maxY: 113, middleX: 125, rightAbove: false },
];
const baitDirections = [undefined, "NE", "SE", "SW", "NW"] as const;
const steps = {
  SE: ["NE", "NW", "SW"],
  SW: ["NW", "NE", "SE"],
} as const;
const circuitOrder = {
  CW: ["Donut", "In", "Out", "In", "Sides"],
  CCW: ["Donut", "Sides", "In", "Out", "In"],
} as const;

function platform({ x, y }: Point2): number | undefined {
  if (x > 90 && x < 108 && y > 107) {
    return 0;
  }
  if (x <= 92 && y > 95) {
    return 1;
  }
  if (y <= 95) {
    return x <= 100 ? 2 : 3;
  }
  return x >= 109 && y > 95 ? 4 : undefined;
}

function readPoint(world: RuleContext["world"], id: string | undefined, query?: PositionOutcome) {
  return positionEvidence(world, id, { maxAgeMs: 1000 }, query);
}

function requestPoints(world: RuleContext["world"], ids: readonly (string | undefined)[]) {
  const actorIds = [...new Set(ids.filter((id): id is string => id !== undefined))];
  // Cached positions can expire before a partial lookup returns.
  return actorIds.some((id) => readPoint(world, id) === undefined)
    ? { actorIds, maxAgeMs: 1000, timeoutMs: 1000 }
    : undefined;
}

// The sampled FFLogs casts retained their facing from at most 91 ms before cast start.
const heroHeadingLeadMs = 100;

function heroHeading(world: RuleContext["world"], id: string, earliest: number) {
  const sample = world.actorPosition(id, { maxAgeMs: 1000 });
  if (
    sample.kind === "available" &&
    sample.observation.elapsedMs >= earliest &&
    sample.observation.event.heading !== undefined
  ) {
    return { heading: sample.observation.event.heading, atMs: sample.observation.elapsedMs };
  }
  return undefined;
}

function localPlatform(world: RuleContext["world"], query?: PositionOutcome) {
  const me = readPoint(world, world.player.id, query);
  return me === undefined ? undefined : platform(me);
}

function beamSide(
  ids: readonly string[],
  index: number | undefined,
  world: RuleContext["world"],
  query?: PositionOutcome,
) {
  const region = index === undefined ? undefined : fangPlatforms[index];
  if (region === undefined) {
    return undefined;
  }
  const positions = ids.map((id) => readPoint(world, id, query));
  if (positions.some((point) => point === undefined)) {
    return undefined;
  }
  const point = positions.find(
    (sample) =>
      sample !== undefined &&
      sample.x > region.minX &&
      sample.x < region.maxX &&
      sample.y > region.minY &&
      sample.y < region.maxY,
  );
  if (point === undefined || point.x === region.middleX) {
    return undefined;
  }
  return point.x > region.middleX === region.rightAbove ? "Right" : "Left";
}

function circuitStep(
  clock: NonNullable<State["circuitClock"]>,
  playerPlatform: number,
  donut: number,
  count: number,
) {
  const index = clock === "CW" ? donut + count : count - donut;
  return circuitOrder[clock][(index - playerPlatform + 10) % 5];
}

function twofoldCall(you: boolean, dir: string, bait: string | undefined) {
  if (you) {
    return callout("passTether", { ...info, values: { dir } });
  }
  return callout(bait === dir ? "baitNear" : "tetherDirection", { ...info, values: { dir } });
}

export const platforms = [
  {
    id: "uv-target",
    eventKind: "headMarker",
    match: { markerId: "000E" },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    postRun: ({ state }) => ({
      state: { ...state, uv: true },
      alerts: [callout("uvTarget", info)],
    }),
  },
  {
    id: "beam-collect",
    eventKind: "ActorControlExtra",
    match: beamSignal,
    condition: ({ state, event }) =>
      state.phase === "two" && state.beams.length < 5 && !state.beams.includes(event.id),
    updateState: ({ state, event }) => ({ ...state, beams: [...state.beams, event.id] }),
  },
  {
    id: "beam-side",
    eventKind: "ActorControlExtra",
    match: beamSignal,
    condition: ({ state, event }) =>
      state.phase === "two" && state.beams.length === 5 && state.beams.at(-1) === event.id,
    suppressMs: 1000,
    delayMs: ({ state }) => (state.uv ? 3000 : 0),
    guard: ({ state }) => state.phase === "two" && state.beams.length === 5,
    request: ({ state, world }) => requestPoints(world, [world.player.id, ...state.beams]),
    postRun: ({ state, world, query }) => {
      const side = beamSide(state.beams, localPlatform(world, query), world, query);
      const next = { ...state, uv: false, beams: [] };
      return side === undefined
        ? { state: next, diagnostic: "insufficientEvidence" }
        : {
            state: next,
            alerts: [callout(side === "Left" ? "global.goLeft" : "global.goRight", info)],
          };
    },
  },
  {
    id: "hero-fang",
    eventKind: "StartsUsing",
    match: { abilityId: ["A463", "A464"], source: fang },
    updateState: ({ state, event }) => ({
      ...state,
      hero: event.abilityId === "A463" ? "Out" : "In",
    }),
  },
  {
    id: "hero-blow",
    eventKind: "StartsUsing",
    match: { abilityId: ["A45F", "A461"], source: boss },
    delayMs: 300,
    capture: ({ event, world, nowMs }) => {
      const earliest = Math.max(0, nowMs - heroHeadingLeadMs);
      const sample = heroHeading(world, event.sourceId, earliest);
      const actor = world.actor(event.sourceId).reference;
      return sample === undefined
        ? { actor, earliest }
        : { actor, earliest, heading: sample.heading };
    },
    guard: ({ event, world, capture }) =>
      world.actor(event.sourceId).matchesReference(capture.actor),
    request: ({ event, world, capture }) =>
      typeof capture.heading === "number" ||
      heroHeading(world, event.sourceId, capture.earliest) !== undefined
        ? undefined
        : {
            actorIds: [event.sourceId],
            maxAgeMs: 1000,
            timeoutMs: 1000,
            notBeforeMs: capture.earliest,
            required: ["heading"],
          },
    postRun: ({ event, state, world, query, capture }) => {
      const earliest = capture.earliest;
      const observed = heroHeading(world, event.sourceId, earliest);
      const answer =
        query?.kind === "positions"
          ? query.positions.find((point) => world.actor(event.sourceId).matches(point.actorId))
          : undefined;
      let heading = typeof capture.heading === "number" ? capture.heading : undefined;
      if (answer?.heading !== undefined && answer.sampledAtMs >= earliest) {
        heading = answer.heading;
      }
      if (
        observed !== undefined &&
        (heading === undefined || observed.atMs >= (answer?.sampledAtMs ?? earliest))
      ) {
        heading = observed.heading;
      }
      if (heading === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const dir = rotate16(
        direction16(headingBearingRadians(heading)),
        event.abilityId === "A45F" ? -4 : 4,
      );
      return {
        alerts: [callout("hero", { ...info, values: { move: state.hero ?? "Unknown", dir } })],
      };
    },
  } satisfies EncounterTrigger<
    State,
    { actor: ActorReference | null; earliest: number; heading?: number }
  >,
  {
    id: "twofold-target",
    eventKind: "Tether",
    match: { id: "0054" },
    updateState: ({ state, event, world }) => ({
      ...state,
      twofoldYou: world.player.matches(event.targetId),
    }),
  },
  {
    id: "twofold-start",
    eventKind: "Tether",
    match: { id: "0054" },
    suppressMs: 50000,
    capture: ({ event, world }) => ({ you: world.player.matches(event.targetId) ? 1 : 0 }),
    guard: ({ state }) => state.phase === "twofold",
    request: ({ event, world }) => requestPoints(world, [event.targetId]),
    postRun: ({ event, state, world, query, capture }) => {
      const target = readPoint(world, event.targetId, query);
      if (target === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const dir = target.x > 100 ? "SE" : "SW";
      const you = capture.you === 1;
      const playerPlatform = localPlatform(world, query);
      const bait = playerPlatform === undefined ? undefined : baitDirections[playerPlatform];
      const warning =
        you && target.y >= 94 ? callout("tetherYou", info) : twofoldCall(you, dir, bait);
      return { state: { ...state, twofoldSide: dir }, alerts: [warning] };
    },
  } satisfies EncounterTrigger<State, { you: number }>,
  {
    id: "twofold-pass",
    eventKind: "ActionEffect",
    match: { abilityId: "A472", source: boss },
    condition: ({ state }) => state.phase === "twofold" && state.twofoldWave < 3,
    suppressMs: 1000,
    capture: ({ state }) => ({ you: state.twofoldYou ? 1 : 0 }),
    guard: ({ state }) => state.phase === "twofold",
    request: ({ world }) => requestPoints(world, [world.player.id]),
    postRun: ({ state, world, query, capture }) => {
      const { twofoldSide, twofoldWave } = state;
      const next = { ...state, twofoldWave: twofoldWave + 1 };
      const dir = twofoldSide === null ? undefined : steps[twofoldSide][twofoldWave];
      if (dir === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const playerPlatform = localPlatform(world, query);
      const bait = playerPlatform === undefined ? undefined : baitDirections[playerPlatform];
      return { state: next, alerts: [twofoldCall(capture.you === 1, dir, bait)] };
    },
  } satisfies EncounterTrigger<State, { you: number }>,
  {
    id: "circuit-clock",
    eventKind: "headMarker",
    match: { markerId: ["01F5", "01F6"] },
    updateState: ({ state, event }) => ({
      ...state,
      circuitClock: event.markerId === "01F5" ? "CW" : "CCW",
    }),
  },
  {
    id: "circuit-order",
    eventKind: "StartsUsingExtra",
    match: { id: "A47A" },
    delayMs: 100,
    task: { cancelOn: cancelCircuit },
    guard: ({ state }) => state.phase === "champion",
    request: ({ world }) => requestPoints(world, [world.player.id]),
    postRun: ({ state, event, world, query }) => {
      const clock = state.circuitClock;
      const start = platform(event);
      const current = localPlatform(world, query);
      if (clock === null || start === undefined || current === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const values = Object.fromEntries(
        Array.from({ length: 5 }, (_, index) => [
          `m${index + 1}`,
          circuitStep(clock, current, start, index) ?? "Unknown",
        ]),
      );
      return {
        state: { ...state, circuitStart: start, circuitPlatform: current, circuitWave: 0 },
        alerts: [callout("circuit", { ...info, values: { ...values, clock } })],
      };
    },
  },
  {
    id: "circuit-barrage-collect",
    eventKind: "StartsUsing",
    match: { abilityId: "A476", source: fang },
    condition: ({ state, event }) =>
      state.phase === "champion" &&
      state.barrage.length < 5 &&
      !state.barrage.includes(event.sourceId),
    updateState: ({ state, event }) => ({ ...state, barrage: [...state.barrage, event.sourceId] }),
  },
  {
    id: "circuit-barrage",
    eventKind: "StartsUsing",
    match: { abilityId: "A476", source: fang },
    condition: ({ state, event }) =>
      state.phase === "champion" &&
      state.barrage.length === 5 &&
      state.barrage.at(-1) === event.sourceId,
    suppressMs: 1000,
    task: { cancelOn: cancelCircuit },
    guard: ({ state }) => state.phase === "champion",
    request: ({ state, world }) => requestPoints(world, [world.player.id, ...state.barrage]),
    postRun: ({ state, world, query }) => {
      const { circuitStart, circuitPlatform, circuitClock, circuitWave } = state;
      const current = localPlatform(world, query);
      const side = beamSide(state.barrage, current, world, query);
      const next = {
        ...state,
        barrage: [],
        circuitPlatform: current ?? null,
        circuitWave: circuitWave + 1,
      };
      if (
        side === undefined ||
        circuitClock === null ||
        circuitStart === null ||
        circuitPlatform === null
      ) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const mechanic = circuitStep(circuitClock, circuitPlatform, circuitStart, circuitWave);
      const alert =
        mechanic === "Sides"
          ? callout(side === "Left" ? "leftSide" : "rightSide", info)
          : callout("circuitStep", { ...info, values: { side, mechanic: mechanic ?? "Unknown" } });
      return { state: next, alerts: [alert] };
    },
  },
] satisfies EncounterTriggers<State>;

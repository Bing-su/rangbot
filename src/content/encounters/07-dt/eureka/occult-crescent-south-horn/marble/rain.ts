import {
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  beforeCastEnds,
  callout,
  directionMessageKey,
  memoryNpcId,
  memoryPosition,
} from "$src/content/api";
import { readSouthHornOptions } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/settings";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";

import {
  firstTwisterAxis,
  icewindClock,
  marbleCrossPattern,
  puddleLocation,
  rainTwoFirstDodge,
  wallIcicleSide,
} from "./patterns";
import { type MarbleState, marbleDragon } from "./state";

const frostCrossNpc = 2014547;
const frostCrossNpcHex = frostCrossNpc.toString(16).toUpperCase();
const spawnOverlapMs = 350;
const puddleDeadlineMs = 500;
const twisterDelayMs = 5700;
const twisterEvidenceMs = 750;
const blizzards = ["7614", "7602"] as const;

function crossData(state: MarbleState, aroundMs: number) {
  return Object.values(state.crossSpawns).filter(({ atMs }) => atMs >= aroundMs - spawnOverlapMs);
}

function crossStrategy({
  state,
  context,
}: Pick<RuleContext, "context"> & { state: Readonly<MarbleState> }) {
  const rain = state.rain;
  if (rain === 1 || rain === 5) {
    return readSouthHornOptions(context.options).imitationRainStrategy === "cross";
  }
  return rain === 2 || rain === 6 || rain === 7;
}

const queryCrosses = {
  id: "marble-rain-cross-query",
  eventKind: "ActionEffect",
  match: { abilityId: "7797", source: marbleDragon },
  condition: ({ state, context }) => crossStrategy({ state: state.marble, context }),
  suppressMs: 1000,
  capture: ({ state }) => ({ rain: state.marble.rain }),
  guard: ({ state, capture }) => state.marble.rain === capture.rain,
  request: ({ state, nowMs }) => {
    const known = crossData(state.marble, nowMs).length;
    const expected = state.marble.rain === 2 ? 3 : 2;
    return known === expected
      ? undefined
      : {
          bnpcId: frostCrossNpc,
          notBeforeMs: Math.max(0, nowMs - spawnOverlapMs),
          maxAgeMs: puddleDeadlineMs + spawnOverlapMs,
          timeoutMs: puddleDeadlineMs,
        };
  },
  postRun: ({ state, query }) =>
    query?.kind === "positions"
      ? { state: { ...state, marble: { ...state.marble, queriedCrosses: query.positions } } }
      : undefined,
} satisfies EncounterTrigger<State, { rain: number | null }>;

const collectTwister = {
  id: "marble-icewind-turn",
  eventKind: "AddedCombatant",
  match: { name: "Icewind" },
  condition: ({ state }) => state.marble.rain === 2 || state.marble.rain === 6,
  suppressMs: 1000,
  delayMs: twisterDelayMs,
  capture: ({ event, state, world }) => ({
    rain: state.marble.rain,
    actor: world.actor(event.id).reference,
  }),
  guard: ({ capture, event, state, world }) =>
    capture.rain === state.marble.rain &&
    capture.actor !== null &&
    world.actor(event.id).matchesReference(capture.actor),
  request: ({ event, nowMs, world }) => {
    const observed = world.actorPosition(event.id, { maxAgeMs: 200 });
    if (observed.kind === "available" && observed.observation.event.heading !== undefined) {
      return undefined;
    }
    return {
      actorIds: [event.id],
      required: ["heading"],
      notBeforeMs: Math.max(0, nowMs - 200),
      maxAgeMs: twisterEvidenceMs,
      timeoutMs: twisterEvidenceMs,
    };
  },
  postRun: ({ event, capture, query, state, world }) => {
    const observed = world.actorPosition(event.id, { maxAgeMs: 200 });
    const fresh = observed.kind === "available" ? observed.observation.event : undefined;
    const position = query?.kind === "positions" ? query.positions[0] : fresh;
    if (position?.heading === undefined || capture.rain === null) {
      return { diagnostic: "insufficientEvidence" };
    }
    const { side, crossAxis } = state.marble;
    const turn = icewindClock(position.x, position.heading, capture.rain);
    if (turn === null) {
      return { diagnostic: "insufficientEvidence" };
    }
    const next = { ...state, marble: { ...state.marble, clock: turn } };
    const direct = capture.rain === 2;
    const key = direct ? "twisterRain2" : "twisterRain6";
    const expectedAxis = side === "W" ? "northSouth" : "eastWest";
    const positionKey = direct ? expectedAxis : crossAxis;
    let order = "unknown";
    if ((direct && side !== null) || (!direct && positionKey !== null)) {
      order = positionKey === firstTwisterAxis(turn) ? "circles" : "crosses";
    }
    const values = { order, turn, axis: firstTwisterAxis(turn) };
    return {
      state: next,
      alerts: [
        callout(order === "unknown" ? key : key + "WithOrder", { severity: "info", values }),
      ],
    };
  },
} satisfies EncounterTrigger<
  State,
  {
    rain: number | null;
    actor: ReturnType<RuleContext["world"]["actor"]>["reference"];
  }
>;

const rainTwoDodge = {
  id: "marble-rain-two-dodge",
  eventKind: "StartsUsing",
  match: { source: marbleDragon, abilityId: blizzards },
  condition: ({ state }) => state.marble.rain === 2,
  suppressMs: 1000,
  delayMs: beforeCastEnds(0),
  capture: ({ state }) => ({ volley: state.marble.blizzards }),
  postRun: ({ event, state, capture }) => {
    const { volley } = capture;
    const { side } = state.marble;
    if (volley === 1 && typeof event.x === "number" && typeof event.y === "number") {
      const cross = event.abilityId === "7614";
      const direction = rainTwoFirstDodge(puddleLocation({ x: event.x, y: event.y }), cross);
      return direction === null
        ? undefined
        : {
            alerts: [
              callout(directionMessageKey(direction), { severity: cross ? "info" : "alert" }),
            ],
          };
    }
    if (volley === 2 && event.abilityId === "7614") {
      const key = side === null ? "marbleAxis.eastWest" : "marbleSide." + side;
      return { alerts: [callout(key)] };
    }
    return volley === 3
      ? { alerts: [callout("marbleAvoidTwister", { severity: "info" })] }
      : undefined;
  },
} satisfies EncounterTrigger<State, { volley: number }>;

export const marbleRainTriggers = [
  {
    id: "marble-imitation-rain-count",
    eventKind: "ActionEffect",
    match: { source: marbleDragon, abilityId: "7687" },
    suppressMs: 1000,
    updateState: ({ state }) => {
      const active = state.marble;
      const rain = active.rain === null ? null : active.rain + 1;
      return {
        ...state,
        marble: {
          ...active,
          rain,
          side: null,
          crossAxis: null,
          blizzards: 0,
          queriedCrosses: [],
          clock: rain === 5 ? null : active.clock,
        },
      };
    },
  },
  {
    id: "marble-rain-cross-spawn",
    eventKind: "CombatantMemory",
    match: { change: ["Add", "Remove"] },
    condition: ({ event, state }) =>
      Object.hasOwn(state.marble.crossSpawns, event.id) ||
      (event.change === "Add" && memoryNpcId(event) === frostCrossNpcHex),
    postRun: ({ event, nowMs, state }) => {
      const current = state.marble.crossSpawns;
      const position =
        event.change === "Add" && memoryNpcId(event) === frostCrossNpcHex
          ? memoryPosition(event)
          : undefined;
      const crosses =
        position === undefined
          ? Object.fromEntries(Object.entries(current).filter(([id]) => id !== event.id))
          : { ...current, [event.id]: { ...position, atMs: nowMs } };
      return { state: { ...state, marble: { ...state.marble, crossSpawns: crosses } } };
    },
  },
  queryCrosses,
  {
    id: "marble-rain-cross-pattern",
    eventKind: "ActionEffect",
    match: { abilityId: "7797", source: marbleDragon },
    condition: ({ state, context }) => crossStrategy({ state: state.marble, context }),
    delayMs: puddleDeadlineMs,
    suppressMs: 1000,
    postRun: ({ state, nowMs }) => {
      const { rain, queriedCrosses, clock, wickedWater } = state.marble;
      if (rain === null) {
        return undefined;
      }
      const observed = crossData(state.marble, nowMs - puddleDeadlineMs);
      const expected = rain === 2 ? 3 : 2;
      const pattern = marbleCrossPattern(
        observed.length === expected ? observed : queriedCrosses,
        rain,
      );
      const next = { ...state, marble: { ...state.marble, ...pattern } };
      const side = pattern.side;
      if (side !== null) {
        if (rain === 2) {
          return { state: next, alerts: [callout("marbleSide." + side, { severity: "info" })] };
        }
        const key = wickedWater ? "marbleRainLaterAndIce" : "marbleRainLater";
        return { state: next, alerts: [callout(key, { severity: "info", values: { side } })] };
      }
      if (rain === 7 && clock !== null && pattern.crossAxis !== null) {
        const order = pattern.crossAxis === firstTwisterAxis(clock) ? "circles" : "crosses";
        return { state: next, alerts: [callout("twisterOrder." + order, { severity: "info" })] };
      }
      return { state: next };
    },
  },
  {
    id: "marble-rain-wall-icicle",
    eventKind: "StartsUsingExtra",
    match: { id: "75E4" },
    condition: ({ context, state }) =>
      (state.marble.rain === 1 || state.marble.rain === 5) &&
      readSouthHornOptions(context.options).imitationRainStrategy === "ice",
    suppressMs: 1000,
    updateState: ({ state, event }) => ({
      ...state,
      marble: { ...state.marble, side: wallIcicleSide(event) },
    }),
  },
  collectTwister,
  {
    id: "marble-rain-blizzard-count",
    eventKind: "StartsUsing",
    match: { source: marbleDragon, abilityId: blizzards },
    suppressMs: 1000,
    updateState: ({ state }) => ({
      ...state,
      marble: { ...state.marble, blizzards: state.marble.blizzards + 1 },
    }),
  },
  rainTwoDodge,
] satisfies EncounterTriggers<State>;

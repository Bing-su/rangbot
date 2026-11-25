import {
  type Direction8,
  type EncounterTrigger,
  type Point2,
  bearingRadians,
  beforeCastEnds,
  callout,
  direction8,
  isCardinal,
  responses,
  rotate8,
} from "$src/content/api";
import type { Triggers } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/settings";
import type { State } from "$src/content/encounters/07-dt/eureka/occult-crescent-south-horn/state";
import { hasCoordinate } from "$src/content/geometry";

import { firstTwisterAxis, nextTwisterAxis } from "./patterns";
import { marbleRainTriggers } from "./rain";
import { type MarbleState, initialMarble, marbleCenter, marbleDragon } from "./state";

const diveEvidenceMs = 750;
const markWater = "0017";

function draconiformDirection(state: MarbleState) {
  if (state.rain === null) {
    return null;
  }
  if (state.rain < 6) {
    return state.side;
  }
  return state.clock === null ? null : firstTwisterAxis(state.clock);
}

const motionRows = [
  "marble-dragon/opening/draconiform-motion-500253",
  "marble-dragon/opening/draconiform-motion-500460",
  "marble-dragon/p1-end/draconiform-motion-502863",
  "marble-dragon/adds/draconiform-motion-507412",
  "marble-dragon/p3-crosses/draconiform-motion-508925",
  "marble-dragon/p3-end/draconiform-motion-509925",
  "marble-dragon/p4-crosses/draconiform-motion-511133",
  "marble-dragon/p4-circles/draconiform-motion-513130",
] as const;
const baitCue = { kind: "timelineCue", eventId: motionRows, beforeMs: 6300 } as const;

function edgeDirection(x: number | "", y: number | ""): Direction8 | null {
  // A position near the arena center may still be from before the move.
  if (
    !hasCoordinate(x) ||
    !hasCoordinate(y) ||
    Math.hypot(x - marbleCenter.x, y - marbleCenter.y) < 10
  ) {
    return null;
  }
  const bearing = bearingRadians(marbleCenter, { x, y });
  return bearing === undefined ? null : direction8(bearing);
}

function opposite(direction: Direction8) {
  return { first: direction, second: rotate8(direction, 4) };
}

function towerGroup(direction: Direction8 | null): string {
  if (direction === null) {
    return "unknown";
  }
  return isCardinal(direction) ? "intercardinal" : "cardinal";
}

const frigidDive = {
  id: "marble-frigid-dive",
  eventKind: "ActionEffect",
  match: { source: marbleDragon, abilityId: "7795" },
  suppressMs: 1000,
  updateState: ({ nowMs, state, event }) => ({
    ...state,
    marble: {
      ...state.marble,
      dive: {
        startedAt: nowMs,
        direction: edgeDirection(event.sourceSnapshot.x, event.sourceSnapshot.y),
      },
    },
  }),
  capture: ({ nowMs }) => ({ startedAt: nowMs }),
  guard: ({ state, capture }) => state.marble.dive?.startedAt === capture.startedAt,
  request: ({ event, state, nowMs }) =>
    state.marble.dive?.direction !== null
      ? undefined
      : {
          actorIds: [event.sourceId],
          notBeforeMs: nowMs,
          maxAgeMs: diveEvidenceMs,
          timeoutMs: diveEvidenceMs,
        },
  postRun: ({ state, query, capture }) => {
    const sample = query?.kind === "positions" ? query.positions[0] : undefined;
    const direction =
      sample === undefined
        ? (state.marble.dive?.direction ?? null)
        : edgeDirection(sample.x, sample.y);
    return {
      state: {
        ...state,
        marble: { ...state.marble, dive: { startedAt: capture.startedAt, direction } },
      },
      alerts: [
        direction === null
          ? callout("marbleDiveThenTowers")
          : callout("marbleDiveAxisThenTowers", { values: opposite(direction) }),
      ],
    };
  },
} satisfies EncounterTrigger<State, { startedAt: number }>;

const clearDive = {
  id: "marble-frigid-dive-clear",
  eventKind: "ActionEffect",
  match: { source: marbleDragon, abilityId: "7615" },
  condition: ({ state }) => state.marble.dive !== null,
  suppressMs: 1000,
  delayMs: 1000,
  capture: ({ state }) => ({ startedAt: state.marble.dive?.startedAt ?? null }),
  guard: ({ state, capture }) => state.marble.dive?.startedAt === capture.startedAt,
  postRun: ({ state }) => ({ state: { ...state, marble: { ...state.marble, dive: null } } }),
} satisfies EncounterTrigger<State, { startedAt: number | null }>;

function arrangedTowers({ x, y }: Point2) {
  if (Math.abs(x + 331) < 1 || Math.abs(x + 343) < 1) {
    return "vertical";
  }
  return Math.abs(y - 151) < 1 || Math.abs(y - 163) < 1 ? "horizontal" : "unknown";
}

export const marbleTriggers = [
  {
    id: "marble-room-seal",
    eventKind: "SystemLogMessage",
    match: { id: "7DC", param1: "1452" },
    updateState: ({ state }) => ({ ...state, marble: { ...initialMarble(), rain: 0 } }),
  },
  {
    id: "marble-add-phase-anchor",
    eventKind: "ActionEffect",
    match: { source: marbleDragon, abilityId: "76D3" },
    suppressMs: 1000,
    updateState: ({ state }) => ({
      ...state,
      marble: { ...state.marble, rain: 2, tankbusterActive: true },
    }),
  },
  {
    id: "marble-wicked-water-phase-anchor",
    eventKind: "StartsUsing",
    match: { source: marbleDragon, abilityId: "77E7" },
    suppressMs: 1000,
    updateState: ({ state }) => ({
      ...state,
      marble: { ...state.marble, rain: 4, tankbusterActive: true },
    }),
  },
  {
    id: "marble-wicked-water-hit-anchor",
    eventKind: "ActionEffect",
    match: { source: marbleDragon, abilityId: "77E7" },
    suppressMs: 1000,
    updateState: ({ state }) => ({
      ...state,
      marble: { ...state.marble, rain: 4, tankbusterActive: true },
    }),
  },
  ...marbleRainTriggers,
  {
    id: "marble-imitation-star",
    eventKind: "StartsUsing",
    match: { source: marbleDragon, abilityId: "77F1" },
    updateState: ({ state }) => ({
      ...state,
      marble: { ...state.marble, tankbusterActive: true },
    }),
    alert: callout("marbleBleedAoe", { severity: "info" }),
  },
  {
    id: "marble-cleave-bait",
    on: baitCue,
    condition: ({ state }) => draconiformDirection(state.marble) === null,
    alert: callout("marbleBaitCleave"),
  },
  ...(["E", "W", "northSouth", "eastWest"] as const).map((direction) => ({
    id: "marble-cleave-bait-" + direction.toLowerCase(),
    on: baitCue,
    condition: ({ state }: { state: { marble: MarbleState } }) =>
      draconiformDirection(state.marble) === direction,
    alert: callout("marbleBaitThen." + direction),
  })),
  {
    id: "marble-draconiform-motion",
    eventKind: "StartsUsing",
    match: { source: marbleDragon, abilityId: "77C1" },
    postRun: ({ state }) => {
      const direction = draconiformDirection(state.marble);
      const key = direction === null ? "global.sides" : "marbleSide." + direction;
      return {
        state: { ...state, marble: { ...state.marble, side: null } },
        alerts: [callout(key)],
      };
    },
  },
  {
    id: "marble-dread-deluge-targets",
    eventKind: "headMarker",
    match: { markerId: "00DA" },
    condition: ({ event, state }) =>
      state.marble.tankbusterActive &&
      state.marble.delugeTargets.length < 6 &&
      !state.marble.delugeTargets.includes(event.targetId),
    postRun: ({ event, state, world }) => {
      const delugeTargets = [...state.marble.delugeTargets, event.targetId];
      const next = { ...state, marble: { ...state.marble, delugeTargets } };
      if (delugeTargets.length < 6) {
        return { state: next };
      }
      if (delugeTargets.some((id) => world.player.matches(id))) {
        return { state: next, alerts: [callout("marbleDelugeSelf")] };
      }
      const severity =
        world.player.isRole("tank") || world.player.isRole("healer") ? "alert" : "info";
      return { state: next, alerts: [callout("marbleDeluge", { severity })] };
    },
  },
  {
    id: "marble-dread-deluge-clear",
    eventKind: "ActionEffect",
    match: { source: marbleDragon, abilityId: "77F0" },
    updateState: ({ state }) => ({ ...state, marble: { ...state.marble, delugeTargets: [] } }),
  },
  frigidDive,
  {
    id: "marble-first-dive-towers",
    eventKind: "StartsUsing",
    match: { source: marbleDragon, abilityId: "93BB" },
    delayMs: beforeCastEnds(0),
    postRun: ({ state }) => {
      const direction = state.marble.dive?.direction ?? null;
      if (direction === null) {
        return { alerts: [callout("marbleDiveTowersUnknown")] };
      }
      return {
        alerts: [
          callout("marbleAxisThenTowers", {
            values: { ...opposite(direction), towers: towerGroup(direction) },
          }),
        ],
      };
    },
  },
  {
    id: "marble-second-dive-towers",
    eventKind: "StartsUsing",
    match: { source: marbleDragon, abilityId: "7614" },
    condition: ({ state }) => state.marble.dive !== null,
    delayMs: beforeCastEnds(0),
    suppressMs: 1000,
    postRun: ({ state }) => ({
      alerts: [callout("marbleTowerGroup." + towerGroup(state.marble.dive?.direction ?? null))],
    }),
  },
  clearDive,
  {
    id: "marble-lifeless-legacy",
    eventKind: "StartsUsing",
    match: { source: marbleDragon, abilityId: "7798" },
    delayMs: beforeCastEnds(7000),
    response: responses.bigAoe(),
  },
  {
    id: "marble-wicked-water",
    eventKind: "headMarker",
    match: { markerId: markWater },
    condition: ({ event, state, world }) =>
      state.marble.tankbusterActive && world.player.matches(event.targetId),
    updateState: ({ state }) => ({ ...state, marble: { ...state.marble, wickedWater: true } }),
    alert: callout("marbleWickedWater", { durationMs: 20000, severity: "info" }),
  },
  {
    id: "marble-wicked-water-reminder",
    eventKind: "headMarker",
    match: { markerId: markWater },
    condition: ({ event, state, world }) =>
      state.marble.tankbusterActive && world.player.matches(event.targetId),
    delayMs: 20000,
    alert: callout("marbleTakeIceHit"),
  },
  {
    id: "marble-gelid-gaol",
    eventKind: "GainsEffect",
    match: { effectId: "10EF" },
    condition: ({ state }) => !state.marble.wickedWater,
    suppressMs: 47000,
    alert: callout("marbleBreakGaols"),
  },
  {
    id: "marble-rain-six-seven-towers",
    eventKind: "StartsUsingExtra",
    match: { id: "A716" },
    condition: ({ state }) => state.marble.dive === null,
    suppressMs: 1000,
    postRun: ({ event, state }) => {
      const arrangement = arrangedTowers(event);
      const clock = state.marble.clock;
      const alert =
        clock === null
          ? callout("marbleTowerLayout." + arrangement)
          : callout("marbleTowersThenAxis", {
              values: { arrangement, axis: nextTwisterAxis(clock) },
            });
      return { alerts: [alert] };
    },
  },
  {
    id: "marble-rain-six-seven-safe-spots",
    eventKind: "StartsUsing",
    match: { source: marbleDragon, abilityId: "7615" },
    condition: ({ state }) => state.marble.dive === null,
    delayMs: beforeCastEnds(0),
    suppressMs: 1000,
    postRun: ({ state }) =>
      state.marble.clock === null
        ? undefined
        : { alerts: [callout("marbleAxis." + nextTwisterAxis(state.marble.clock))] },
  },
] satisfies Triggers;

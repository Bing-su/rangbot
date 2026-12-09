import {
  type Direction8,
  type EncounterTrigger,
  type RuleContext,
  bearingRadians,
  beforeCastEnds,
  callout,
  direction8,
  rotate8,
} from "$src/content/api";
import type { PositionOutcome } from "$src/engine/input/position-query";

import type { Triggers } from "./settings";
import type { State } from "./state";

type GuidanceCapture = { id: string; expiresAtMs: number };
const arenaTask = { cancelOn: { triggerId: "arena-tethers-reset" } };
const puddleGuidanceDurationMs = 6000;
const towerGuidanceDurationMs = (castTimeMs: number) => Math.max(1, castTimeMs - 4000);

const requestPlayer = ({ world }: RuleContext<"StartsUsing" | "headMarker", State>) => {
  const id = world.player.id;
  return id === undefined ? undefined : { actorIds: [id], maxAgeMs: 1000, timeoutMs: 1000 };
};

function queriedPlayer(world: RuleContext["world"], query: PositionOutcome | undefined) {
  return query?.kind === "positions"
    ? query.positions.find(({ actorId }) => world.player.matches(actorId))
    : undefined;
}

function isFrontOfMeteorLines(playerX: number, pattern: NonNullable<State["meteorain"]>): boolean {
  const playerOnWestPlatform = playerX < 100;
  const innerLineOnWest = pattern === "westIn";
  return playerOnWestPlatform === innerLineOnWest;
}

export function stretchDirection(x: number, y: number): Direction8 | undefined {
  if (x === 100 || y === 100) {
    return undefined;
  }
  if (x > 100) {
    return y < 100 ? "SW" : "NW";
  }
  return y < 100 ? "SE" : "NE";
}

export const arenaSplitTriggers = [
  {
    id: "meteorain-map",
    eventKind: "MapEffect",
    match: { flags: "00200010", location: ["16", "17"] },
    condition: ({ state }) => state.phase === "arenaSplit",
    updateState: ({ event, state }) => ({
      ...state,
      meteorain: event.location === "16" ? "westIn" : "westOut",
    }),
  },
  {
    id: "meteor-tethers-collect",
    eventKind: "Tether",
    match: { id: ["0039", "00F9"] },
    condition: ({ state }) =>
      (state.phase === "arenaSplit" && state.tethers.length < 4) || state.phase === "ecliptic",
    updateState: ({ event, state, world }) => {
      const id = world.actor(event.targetId).id;
      return id === undefined || state.tethers.includes(id)
        ? state
        : { ...state, tethers: [...state.tethers, id] };
    },
  },
  {
    id: "arena-tether-stretch-later",
    eventKind: "Tether",
    match: { id: ["0039", "00F9"] },
    condition: ({ event, state, world }) =>
      state.phase === "arenaSplit" && world.player.matches(event.targetId) && !state.calledTether,
    updateState: ({ state }) => ({ ...state, calledTether: true }),
    delayMs: 100,
    guard: ({ state }) => state.phase === "arenaSplit",
    task: arenaTask,
    postRun: ({ event, state, world }) => {
      const position = world.actorPosition(event.sourceId, { maxAgeMs: 30000 });
      const stretch =
        position.kind === "available"
          ? (stretchDirection(position.observation.event.x, position.observation.event.y) ?? null)
          : null;
      return {
        state: { ...state, stretch },
        alerts: [
          callout(stretch === null ? "tetherLater" : "tetherDirectionLater", {
            severity: "info",
            values: { direction: stretch ?? "unknown" },
          }),
        ],
      };
    },
  },
  {
    id: "arena-fire-breath-later",
    eventKind: "Tether",
    match: { id: ["0039", "00F9"] },
    condition: ({ state, world }) =>
      state.phase === "arenaSplit" &&
      state.tethers.length === 4 &&
      !state.calledBait &&
      world.player.id !== undefined &&
      !state.tethers.includes(world.player.id),
    updateState: ({ state }) => ({ ...state, calledBait: true }),
    delayMs: 100,
    guard: ({ state }) => state.phase === "arenaSplit",
    task: arenaTask,
    alert: callout("fireBreathLater", { severity: "info" }),
  },
  {
    id: "explosion-towers",
    eventKind: "StartsUsing",
    match: { abilityId: "B444", source: "The Tyrant" },
    condition: ({ state }) => state.phase === "arenaSplit",
    guard: ({ state }) => state.phase === "arenaSplit",
    task: arenaTask,
    delayMs: beforeCastEnds(6000),
    capture: ({ nowMs, event }) => ({
      id: `explosion-towers:${nowMs}`,
      expiresAtMs:
        nowMs + Math.max(0, event.castTimeMs - 6000) + towerGuidanceDurationMs(event.castTimeMs),
    }),
    suppressMs: 1000,
    request: (context) => {
      const { state, world } = context;
      if (
        world.player.id === undefined ||
        !state.tethers.includes(world.player.id) ||
        state.stretch === null
      ) {
        return undefined;
      }
      return requestPlayer(context);
    },
    postRun: ({ event, state, world, query, capture }) => {
      const player = queriedPlayer(world, query);
      const hasTether = world.player.id !== undefined && state.tethers.includes(world.player.id);
      if (world.player.id !== undefined && !hasTether && state.tethers.length === 4) {
        return { alerts: [callout("baitTowers", { ...capture, speechKey: "baitTowersSpeech" })] };
      }
      if (!hasTether || player === undefined || state.stretch === null) {
        return {
          diagnostic: "insufficientEvidence",
          alerts: [callout("knockbackTowers", capture)],
        };
      }
      const destination = state.stretch.endsWith("E") ? "east" : "west";
      const same = (player.x < 100 ? "west" : "east") === destination;
      let messageKey = destination === "east" ? "eastTowers" : "westTowers";
      if (same) {
        messageKey = "sameTowers";
      }
      return {
        alerts: [
          callout(messageKey, {
            id: capture.id,
            durationMs: towerGuidanceDurationMs(event.castTimeMs),
            speechKey: `${messageKey}Speech`,
          }),
        ],
      };
    },
  } satisfies EncounterTrigger<State, GuidanceCapture>,
  {
    id: "fire-breath-and-puddles",
    eventKind: "headMarker",
    match: { markerId: "00F4" },
    condition: ({ event, state, world }) =>
      state.phase === "arenaSplit" && world.player.matches(event.targetId),
    guard: ({ state }) => state.phase === "arenaSplit",
    task: arenaTask,
    capture: ({ nowMs }) => ({
      id: `fire-breath:${nowMs}`,
      expiresAtMs: nowMs + puddleGuidanceDurationMs,
    }),
    request: (context) => (context.state.meteorain === null ? undefined : requestPlayer(context)),
    postRun: ({ state, world, query, capture }) => {
      const player = queriedPlayer(world, query);
      if (state.meteorain === null || player === undefined) {
        return { alerts: [callout("fireBreathFallback", capture)] };
      }
      const front = isFrontOfMeteorLines(player.x, state.meteorain);
      const messageKey = front ? "fireBreathFront" : "fireBreathBack";
      return {
        alerts: [
          callout(messageKey, {
            id: capture.id,
            durationMs: puddleGuidanceDurationMs,
            speechKey: `${messageKey}Speech`,
          }),
        ],
      };
    },
  } satisfies EncounterTrigger<State, GuidanceCapture>,
  {
    id: "tether-bait-puddles",
    eventKind: "headMarker",
    match: { markerId: "00F4" },
    condition: ({ state, world }) =>
      state.phase === "arenaSplit" &&
      world.player.id !== undefined &&
      state.tethers.includes(world.player.id),
    guard: ({ state }) => state.phase === "arenaSplit",
    task: arenaTask,
    capture: ({ nowMs }) => ({
      id: `tether-puddles:${nowMs}`,
      expiresAtMs: nowMs + puddleGuidanceDurationMs,
    }),
    suppressMs: 1000,
    request: (context) =>
      context.state.meteorain === null || context.state.stretch === null
        ? undefined
        : requestPlayer(context),
    postRun: ({ state, world, query, capture }) => {
      const player = queriedPlayer(world, query);
      if (state.meteorain === null || player === undefined || state.stretch === null) {
        return { alerts: [callout("tetherPuddlesFallback", capture)] };
      }
      const front = isFrontOfMeteorLines(player.x, state.meteorain);
      const messageKey = front ? "tetherPuddlesFront" : "tetherPuddlesBack";
      return {
        alerts: [
          callout(messageKey, {
            id: capture.id,
            durationMs: puddleGuidanceDurationMs,
            speechKey: `${messageKey}Speech`,
            values: { direction: state.stretch },
          }),
        ],
      };
    },
  } satisfies EncounterTrigger<State, GuidanceCapture>,
  {
    id: "arena-tethers-reset",
    eventKind: "ActionEffect",
    match: { abilityId: "B442", source: "The Tyrant" },
    condition: ({ state }) => state.phase === "arenaSplit",
    suppressMs: 9999000,
    updateState: ({ state }) => ({
      ...state,
      meteorain: null,
      stretch: null,
      tethers: [],
      calledTether: false,
      calledBait: false,
    }),
  },
  {
    id: "ecliptic-tether-stretch",
    eventKind: "Tether",
    match: { id: ["0039", "00F9"] },
    condition: ({ event, state, world }) =>
      state.phase === "ecliptic" && world.player.matches(event.targetId),
    suppressMs: 9999000,
    postRun: ({ event, world, context }) => {
      const position = world.actorPosition(event.sourceId, { maxAgeMs: 30000 });
      if (position.kind !== "available") {
        return { diagnostic: "insufficientEvidence" };
      }
      const bearing = bearingRadians({ x: 100, y: 100 }, position.observation.event);
      if (bearing === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const direction = rotate8(
        direction8(bearing),
        context.options.majesticMeteowrathTetherDir === "ccw" ? 3 : 5,
      );
      return { alerts: [callout("stretchTether", { severity: "info", values: { direction } })] };
    },
  },
] satisfies Triggers;

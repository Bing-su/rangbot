import {
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  beforeCastEnds,
  callout,
  direction8,
  rotate8,
} from "$src/content/api";

import { readR11sOptions } from "./settings";
import type { State } from "./state";

type GuidanceCapture = { outputId: string; expiresAtMs: number };
const arenaTask = { cancelOn: { triggerId: "arena-tethers-reset" } };

const towersEarly = {
  id: "explosion-towers-early",
  eventKind: "StartsUsing",
  match: { abilityId: "B444", source: "The Tyrant" },
  condition: ({ state }) => state.phase === "arenaSplit",
  guard: ({ state }) => state.phase === "arenaSplit",
  task: arenaTask,
  delayMs: beforeCastEnds(6000),
  capture: ({ nowMs, event }) => ({
    outputId: `explosion-towers:${nowMs}`,
    expiresAtMs:
      nowMs + Math.max(0, event.castTimeMs - 6000) + Math.max(1, event.castTimeMs - 4000),
  }),
  suppressMs: 1000,
  postRun: ({ state, world, capture }) => ({
    alerts: [
      callout(
        world.player.id !== undefined &&
          state.tethers.length === 4 &&
          !state.tethers.includes(world.player.id)
          ? "baitTowers"
          : "knockbackTowers",
        { id: capture.outputId, expiresAtMs: capture.expiresAtMs },
      ),
    ],
  }),
} satisfies EncounterTrigger<State, GuidanceCapture>;

const fireBreathEarly = {
  id: "fire-breath-and-puddles-early",
  eventKind: "headMarker",
  match: { markerId: "00F4" },
  condition: ({ event, state, world }) =>
    state.phase === "arenaSplit" && world.player.matches(event.targetId),
  guard: ({ state }) => state.phase === "arenaSplit",
  task: arenaTask,
  capture: ({ nowMs }) => ({
    outputId: `fire-breath:${nowMs}`,
    expiresAtMs: nowMs + 6000,
  }),
  postRun: ({ capture }) => ({
    alerts: [
      callout("fireBreathFallback", { id: capture.outputId, expiresAtMs: capture.expiresAtMs }),
    ],
  }),
} satisfies EncounterTrigger<State, GuidanceCapture>;

const tetherPuddlesEarly = {
  id: "tether-bait-puddles-early",
  eventKind: "headMarker",
  match: { markerId: "00F4" },
  condition: ({ state, world }) =>
    state.phase === "arenaSplit" &&
    world.player.id !== undefined &&
    state.tethers.includes(world.player.id),
  suppressMs: 1000,
  capture: ({ nowMs }) => ({
    outputId: `tether-puddles:${nowMs}`,
    expiresAtMs: nowMs + 6000,
  }),
  guard: ({ state }) => state.phase === "arenaSplit",
  task: arenaTask,
  postRun: ({ capture }) => ({
    alerts: [
      callout("tetherPuddlesFallback", { id: capture.outputId, expiresAtMs: capture.expiresAtMs }),
    ],
  }),
} satisfies EncounterTrigger<State, GuidanceCapture>;

const requestPlayer = ({ world }: RuleContext<"StartsUsing" | "headMarker", State>) => {
  const id = world.player.id;
  return id === undefined ? undefined : { actorIds: [id], maxAgeMs: 1000, timeoutMs: 1000 };
};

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
  towersEarly,
  {
    ...towersEarly,
    id: "explosion-towers",
    eventKind: "StartsUsing",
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
    postRun: ({ state, world, query, capture }) => {
      const player =
        query?.kind === "positions"
          ? query.positions.find((position) => world.player.matches(position.actorId))
          : undefined;
      const { expiresAtMs } = capture;
      if (world.player.id === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const hasTether = state.tethers.includes(world.player.id);
      if (!hasTether && state.tethers.length === 4) {
        return undefined;
      }
      if (!hasTether || player === undefined || state.stretch === null) {
        return {
          diagnostic: "insufficientEvidence",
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
            id: capture.outputId,
            speechKey: undefined,
            expiresAtMs,
          }),
        ],
      };
    },
  } satisfies EncounterTrigger<State, GuidanceCapture>,
  fireBreathEarly,
  {
    ...fireBreathEarly,
    id: "fire-breath-and-puddles",
    eventKind: "headMarker",
    request: (context) => (context.state.meteorain === null ? undefined : requestPlayer(context)),
    postRun: ({ state, world, query, capture }) => {
      const player =
        query?.kind === "positions"
          ? query.positions.find((position) => world.player.matches(position.actorId))
          : undefined;
      if (state.meteorain === null || player === undefined) {
        return undefined;
      }
      const front = isFrontOfMeteorLines(player.x, state.meteorain);
      return {
        alerts: [
          callout(front ? "fireBreathFront" : "fireBreathBack", {
            id: capture.outputId,
            speechKey: undefined,
            expiresAtMs: capture.expiresAtMs,
          }),
        ],
      };
    },
  } satisfies EncounterTrigger<State, GuidanceCapture>,
  tetherPuddlesEarly,
  {
    ...tetherPuddlesEarly,
    id: "tether-bait-puddles",
    eventKind: "headMarker",
    request: (context) =>
      context.state.meteorain === null || context.state.stretch === null
        ? undefined
        : requestPlayer(context),
    postRun: ({ state, world, query, capture }) => {
      const player =
        query?.kind === "positions"
          ? query.positions.find((position) => world.player.matches(position.actorId))
          : undefined;
      if (state.meteorain === null || player === undefined || state.stretch === null) {
        return undefined;
      }
      const front = isFrontOfMeteorLines(player.x, state.meteorain);
      return {
        alerts: [
          callout(front ? "tetherPuddlesFront" : "tetherPuddlesBack", {
            id: capture.outputId,
            speechKey: undefined,
            expiresAtMs: capture.expiresAtMs,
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
        readR11sOptions(context.options).majesticMeteowrathTetherDir === "ccw" ? 3 : 5,
      );
      return { alerts: [callout("stretchTether", { severity: "info", values: { direction } })] };
    },
  },
] satisfies EncounterTriggers<State>;

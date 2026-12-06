import {
  type Direction8,
  type EncounterTriggers,
  type Point2,
  type RuleContext,
  bearingRadians,
  callout,
  direction8,
  directions8,
  hasCoordinate,
} from "$src/content/api";
import { sortBy } from "es-toolkit";

import { type SnakeTarget, type State, center } from "./state";

const firstEffects = ["BBC", "BBD", "D17", "CFE"] as const;
const secondEffects = ["D17", "D18", "CFF"] as const;

export function octant(position: Point2): Direction8 | undefined {
  const bearing = bearingRadians(center, position);
  return bearing === undefined ? undefined : direction8(bearing);
}

function gorgonDirections(gorgons: State["gorgons"]) {
  const directions = new Set(gorgons.map(({ position }) => octant(position)));
  const sorted = directions8.filter((direction) => directions.has(direction));
  if (sorted.length !== gorgons.length) {
    return undefined;
  }
  if (sorted.length === 4) {
    return callout(sorted.includes("N") ? "lookIntercards" : "lookCardinals", { severity: "info" });
  }
  const [dir1, dir2] = sorted;
  return dir1 === undefined || dir2 === undefined
    ? undefined
    : callout("gorgons", { severity: "info", values: { dir1, dir2 } });
}

function collectDebuff(
  current: SnakeTarget,
  {
    effectId,
    durationMs,
  }: Pick<RuleContext<"GainsEffect", State>["event"], "effectId" | "durationMs">,
  second: boolean,
): SnakeTarget {
  if (second) {
    switch (effectId) {
      case "D17":
        return { ...current, earlyGaze: durationMs < 24000 };
      case "D18":
        return { ...current, secondEffect: "shriek" };
      case "CFF":
        return { ...current, secondEffect: "stack" };
      default:
        return current;
    }
  }
  switch (effectId) {
    case "BBC":
    case "BBD":
      return { ...current, firstOrder: effectId === "BBC" ? 1 : 2 };
    case "D17":
    case "CFE":
      return { ...current, firstEffect: effectId === "D17" ? "gaze" : "poison" };
    default:
      return current;
  }
}

function firstSnakeAlerts(context: RuleContext<"GainsEffect", State>) {
  const { state, world } = context;
  const own = world.player.id === undefined ? undefined : state.snakeTargets[world.player.id];
  if (own?.firstOrder === undefined || own.firstEffect === undefined) {
    return [];
  }
  const partner = Object.entries(state.snakeTargets).find(
    ([id, target]) =>
      !world.player.matches(id) &&
      target.firstOrder === own.firstOrder &&
      target.firstEffect === own.firstEffect,
  )?.[1].name;
  return [
    callout(`snake.${own.firstOrder}-${own.firstEffect}`, {
      severity: own.firstOrder === 1 ? "alert" : "info",
      values: { player: partner ?? "???" },
    }),
  ];
}

function secondSnakeAlerts(context: RuleContext<"GainsEffect", State>) {
  const { state, world } = context;
  const own = world.player.id === undefined ? undefined : state.snakeTargets[world.player.id];
  if (own?.earlyGaze === undefined) {
    return [];
  }
  const friends = Object.entries(state.snakeTargets)
    .filter(
      ([id, target]) =>
        !world.player.matches(id) &&
        target.earlyGaze !== undefined &&
        target.secondEffect === own.secondEffect,
    )
    .map(([, target]) => target.name);
  const alert = callout(own.earlyGaze ? "snake.early-gaze" : "snake.late-gaze", {
    durationMs: 6000,
  });
  const [player1, player2, player3] = friends;
  const info = { severity: "info" as const, durationMs: 6000, speechKey: undefined };
  if (own.secondEffect !== undefined) {
    return [
      alert,
      callout(`snake.${own.secondEffect}`, { ...info, values: { player: player1 ?? "???" } }),
    ];
  }
  if (player1 !== undefined && player2 !== undefined && player3 !== undefined) {
    return [alert, callout("snake.no-debuff", { ...info, values: { player1, player2, player3 } })];
  }
  return [alert];
}

export const snakeTriggers: EncounterTriggers<State> = [
  {
    id: "gorgon-collect",
    eventKind: "AddedCombatant",
    condition: ({ event, state }) =>
      event.npcNameId === "11517" &&
      event.npcBaseId === "15052" &&
      !state.gorgons.some(({ id }) => id === event.id),
    updateState: ({ state, event }) => {
      if (!hasCoordinate(event.x) || !hasCoordinate(event.y)) {
        return state;
      }
      return {
        ...state,
        gorgons: [...state.gorgons, { id: event.id, position: { x: event.x, y: event.y } }],
      };
    },
  },
  {
    id: "gorgon-location",
    eventKind: "StartsUsing",
    match: { abilityId: "792B" },
    suppressMs: 1000,
    postRun: ({ state }) => {
      const sorted = sortBy(state.gorgons, ["id"]);
      const count = state.gorgonWave < 2 ? 2 : 4;
      const alert = sorted.length < count ? undefined : gorgonDirections(sorted.slice(-count));
      return {
        state: {
          ...state,
          gorgonWave: state.gorgonWave + 1,
          gorgons: sorted.slice(0, -count),
        },
        alerts: alert === undefined ? [] : [alert],
      };
    },
  },
  {
    id: "snake-debuff-collect",
    eventKind: "GainsEffect",
    match: { effectId: [...firstEffects, "D18", "CFF"] },
    updateState: ({ state, event }) => {
      const old = state.snakeTargets[event.targetId] ?? { name: event.target };
      const next = collectDebuff(old, event, state.secondSnakes);
      return { ...state, snakeTargets: { ...state.snakeTargets, [event.targetId]: next } };
    },
  },
  {
    id: "first-snake-assignments",
    eventKind: "GainsEffect",
    match: { effectId: firstEffects },
    condition: ({ state }) => !state.secondSnakes,
    delayMs: 300,
    suppressMs: 1000,
    postRun: (context) => ({
      state: { ...context.state, secondSnakes: true, snakeTargets: {} },
      alerts: firstSnakeAlerts(context),
    }),
  },
  {
    id: "second-snake-assignments",
    eventKind: "GainsEffect",
    match: { effectId: secondEffects },
    condition: ({ state }) => state.secondSnakes,
    delayMs: 300,
    suppressMs: 1000,
    postRun: (context) => ({ alerts: secondSnakeAlerts(context) }),
  },
];

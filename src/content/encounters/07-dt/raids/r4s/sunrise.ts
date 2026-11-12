import {
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  type RuleContext,
  bearingRadians,
  callout,
  direction8,
  headingBearingRadians,
  produce,
} from "$src/content/api";
import { replicaPoint, replicaRequest } from "$src/content/encounters/07-dt/raids/replica-position";
import type { Immutable } from "immer";

import { intercards, isCardinal, replicaDirection } from "./replicas";
import { readR4sOptions } from "./settings";
import type { State, Sunrise } from "./state";

type Axis = "NS" | "EW";
export function sunriseTowerAxis(
  point: Point2 & { heading?: number | undefined },
  afterJump = false,
): Axis | undefined {
  const location = replicaDirection(point);
  if (
    location === undefined ||
    (!afterJump && !isCardinal(location)) ||
    point.heading === undefined
  ) {
    return undefined;
  }
  const opposite = isCardinal(direction8(headingBearingRadians(point.heading)));
  let northSouth = location === "N" || location === "S";
  if (afterJump) {
    // The source rounds the moved clone to four directions; its landing can be off a cardinal.
    const bearing = bearingRadians({ x: 100, y: 165 }, point);
    if (bearing === undefined) {
      return undefined;
    }
    northSouth = Math.round(bearing / (Math.PI / 2)) % 2 === 0;
  }
  return northSouth === opposite ? "NS" : "EW";
}
function towerDirection(axis: Axis | null, role: string | undefined, priority: boolean): string {
  if (axis === null) {
    return "unknown";
  }
  if (priority && role === "dps") {
    return axis === "NS" ? "N" : "E";
  }
  if (priority && (role === "tank" || role === "healer")) {
    return axis === "NS" ? "S" : "W";
  }
  return axis;
}
function cannonBait(axis: Axis | null, selected: Direction8 | undefined, uptime: boolean): string {
  if (axis === null) {
    return "unknown";
  }
  const opposite = axis === "NS" ? "EW" : "NS";
  const baitAxis = uptime ? axis : opposite;
  if (selected === undefined) {
    return baitAxis;
  }
  if (baitAxis === "NS") {
    return selected === "NE" || selected === "NW" ? "N" : "S";
  }
  return selected === "NE" || selected === "SE" ? "E" : "W";
}
function cannonChoices(
  cannons: readonly { direction: Direction8; color: "blue" | "yellow" }[],
  color: "blue" | "yellow",
  role: string | undefined,
  priority: boolean,
) {
  const matching = cannons
    .filter((cannon) => cannon.color === color)
    .map(({ direction }) => direction);
  // A partial color set cannot establish which cannon wins a role priority.
  const complete =
    cannons.length === 4 &&
    new Set(cannons.map(({ direction }) => direction)).size === 4 &&
    matching.length === 2;
  if (!complete) {
    return { first: "unknown", second: "unknown", selected: undefined };
  }
  if (priority && role !== undefined) {
    const order: Direction8[] = role === "dps" ? ["NE", "SE", "SW"] : ["NW", "SW", "SE"];
    const selected = order.find((direction) => matching.includes(direction));
    return { first: selected ?? "unknown", second: "unknown", selected };
  }
  return { first: matching[0] ?? "unknown", second: matching[1] ?? "unknown", selected: undefined };
}
function sunriseCallout(
  sunrise: Immutable<Sunrise>,
  axis: Axis | null,
  cannons: readonly { direction: Direction8; color: "blue" | "yellow" }[],
  options: ReturnType<typeof readR4sOptions>,
  world: RuleContext["world"],
  durationMs: number,
) {
  const debuff = sunrise.debuff;
  if (debuff === null) {
    return undefined;
  }
  const job = world.player.job();
  const role = job.kind === "available" ? job.definition?.combatRole : undefined;
  const priority = options.sunrise === "snakePrio";
  const towers = debuff.long === (sunrise.round === 0);
  if (towers) {
    const direction = towerDirection(axis, role, priority);
    return callout("sunriseTower", { durationMs, values: { direction } });
  }
  const color = debuff.color === "yellow" ? "blue" : "yellow";
  const { first, second, selected } = cannonChoices(cannons, color, role, priority);
  const bait = cannonBait(axis, selected, options.sunriseUptime);
  return callout(
    selected === undefined && first !== "unknown" ? "sunriseCannons" : "sunriseCannon",
    {
      durationMs,
      values: { color, first, second, bait, mode: options.sunriseUptime ? "Uptime" : "Normal" },
    },
  );
}
export const sunrise: EncounterTriggers<State> = [
  {
    id: "sunrise-debuff",
    eventKind: "GainsEffect",
    match: { effectId: ["FA0", "FA1"] },
    condition: ({ state, event, world }) =>
      state.phase === "sunrise" &&
      state.sunrise.debuff === null &&
      world.player.matches(event.targetId),
    postRun: ({ state, event }) => {
      const color = event.effectId === "FA0" ? "yellow" : "blue";
      const long = event.durationMs > 30000;
      return {
        state: { ...state, sunrise: { ...state.sunrise, debuff: { color, long } } },
        alerts: [callout(`sunriseDebuff${color}${long ? "Long" : "Short"}`, { severity: "info" })],
      };
    },
  },
  {
    id: "sunrise-jumping-clone",
    eventKind: "ActorControlExtra",
    match: { category: "003F", param1: "1C" },
    condition: ({ state }) =>
      state.phase === "sunrise" && state.sunrise.round === 0 && state.sunrise.clone === null,
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.id);
      if (actor.id === undefined) {
        return state;
      }
      const clone = { id: actor.id, generation: actor.generation ?? null };
      return produce(state, (draft) => {
        draft.sunrise.clone = clone;
      });
    },
  },
  {
    id: "sunrise-second-towers",
    eventKind: "ActorMove",
    match: {},
    condition: ({ state, event, world }) =>
      state.phase === "sunrise" &&
      state.sunrise.round === 1 &&
      state.sunrise.clone !== null &&
      world.actor(state.sunrise.clone.id).matches(event.id) &&
      (world.actor(event.id).generation ?? null) === state.sunrise.clone.generation,
    updateState: ({ state, event }) => ({
      ...state,
      sunrise: { ...state.sunrise, towerAxis: sunriseTowerAxis(event, true) ?? null },
    }),
  },
  {
    id: "sunrise-cannon-collect",
    eventKind: "GainsEffect",
    match: { effectId: "B9A", count: ["2F4", "2F5"] },
    condition: ({ state, nowMs }) =>
      state.phase === "sunrise" &&
      state.sunrise.round < 2 &&
      (state.sunrise.resolvedAtMs === null || nowMs - state.sunrise.resolvedAtMs >= 1000),
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.targetId);
      if (actor.id === undefined || state.sunrise.cannons.some(({ id }) => actor.matches(id))) {
        return state;
      }
      const cannon: Sunrise["cannons"][number] = {
        id: actor.id,
        generation: actor.generation ?? null,
        color: event.count === "2F4" ? "yellow" : "blue",
      };
      return produce(state, (draft) => {
        draft.sunrise.cannons.push(cannon);
      });
    },
  },
  {
    id: "sunrise-resolve",
    eventKind: "GainsEffect",
    match: { effectId: "B9A", count: ["2F4", "2F5"] },
    condition: ({ state, nowMs }) =>
      state.phase === "sunrise" &&
      state.sunrise.round < 2 &&
      (state.sunrise.resolvedAtMs === null || nowMs - state.sunrise.resolvedAtMs >= 1000),
    capture: ({ state, nowMs }) => ({
      phase: state.sabbathSequence,
      round: state.sunrise.round,
      dueAtMs: nowMs + 200,
    }),
    delayMs: 200,
    suppressMs: 1000,
    guard: ({ state, capture }) =>
      state.phase === "sunrise" &&
      state.sabbathSequence === capture.phase &&
      state.sunrise.round === capture.round,
    request: ({ state, world }) => {
      if (state.sunrise.cannons.length !== 4) {
        return undefined;
      }
      const refs = [...state.sunrise.cannons];
      const clone = state.sunrise.round === 0 ? state.sunrise.clone : null;
      return replicaRequest(clone === null ? refs : [...refs, clone], world);
    },
    postRun: ({ state, world, query, capture, context, nowMs }) => {
      const mechanic = state.sunrise;
      const next = produce(state, (draft) => {
        draft.sunrise.round += 1;
        draft.sunrise.cannons = [];
        draft.sunrise.towerAxis = null;
        draft.sunrise.resolvedAtMs = nowMs;
      });
      if (mechanic.cannons.length !== 4) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      let axis = mechanic.towerAxis;
      if (mechanic.round === 0 && mechanic.clone !== null) {
        const point = replicaPoint(mechanic.clone, world, query);
        axis = point === undefined ? null : (sunriseTowerAxis(point) ?? null);
      }
      const cannons: { direction: Direction8; color: "blue" | "yellow" }[] = [];
      for (const cannon of mechanic.cannons) {
        const point = replicaPoint(cannon, world, query);
        const direction = point === undefined ? undefined : replicaDirection(point);
        if (direction !== undefined && intercards.some((corner) => corner === direction)) {
          cannons.push({ direction, color: cannon.color });
        }
      }
      const alert = sunriseCallout(
        mechanic,
        axis,
        cannons,
        readR4sOptions(context.options),
        world,
        5000 - (nowMs - capture.dueAtMs),
      );
      return {
        state: next,
        ...(axis === null || cannons.length !== 4 || mechanic.debuff === null
          ? { diagnostic: "insufficientEvidence" as const }
          : {}),
        alerts: alert === undefined ? [] : [alert],
      };
    },
  } satisfies EncounterTrigger<State, { phase: number; round: number; dueAtMs: number }>,
];

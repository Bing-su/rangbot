import {
  type EncounterTrigger,
  type EncounterTriggers,
  type Point2,
  bearingRadians,
  callout,
  direction16,
  direction8,
  headingBearingRadians,
  positionEvidence,
  rotate16,
  rotate8,
} from "$src/content/api";

import type { State } from "./state";

const center = { x: 100, y: 100 };
const boss = "Howling Blade";
const reign = ["A911", "A912", "A913", "A914"] as const;
const inside = (id: string) => id === "A911" || id === "A912";
const info = { severity: "info" } as const;
function direction(point: Point2) {
  const bearing = bearingRadians(center, point);
  return bearing === undefined ? undefined : direction8(bearing);
}
const diagonal = (dir: ReturnType<typeof direction>): boolean =>
  dir === "NE" || dir === "NW" || dir === "SE" || dir === "SW";
const nearTower = (value: number) => Math.abs(value - 93) <= 1 || Math.abs(value - 107) <= 1;
function safeCorner(point: Point2, state: Pick<State, "diagonal" | "towerAxis">) {
  if (state.diagonal === null) {
    return undefined;
  }
  let axis = state.towerAxis;
  if (axis === null && point.y > 99 && point.y < 100) {
    axis = "NS";
  }
  if (axis === null && point.x > 99 && point.x < 101) {
    axis = "EW";
  }
  if (axis === "EW" && point.y !== 100) {
    if (state.diagonal === "SENW") {
      return point.y < 100 ? "NW" : "SE";
    }
    return point.y < 100 ? "NE" : "SW";
  }
  if (axis === "NS" && point.x !== 100) {
    if (state.diagonal === "SENW") {
      return point.x < 100 ? "NW" : "SE";
    }
    return point.x > 100 ? "NE" : "SW";
  }
  return undefined;
}
const control = { category: "0197", param1: "11D1" };
type LandingCapture = { generation: number | null; castEnd: number };
export const opening = [
  {
    id: "reign-later",
    eventKind: "StartsUsing",
    match: { abilityId: reign, source: boss },
    postRun: ({ event }) => ({
      alerts: [callout(inside(event.abilityId) ? "inLater" : "outLater", info)],
    }),
  },
  {
    id: "reign-landing",
    eventKind: "StartsUsing",
    match: { abilityId: reign, source: boss },
    capture: ({ event, world, nowMs }) => ({
      generation: world.actor(event.sourceId).generation ?? null,
      castEnd: nowMs + event.castTimeMs,
    }),
    delayMs: ({ event }) => event.castTimeMs + 1200,
    guard: ({ event, world, capture }) =>
      (world.actor(event.sourceId).generation ?? null) === capture.generation,
    request: ({ event, world, capture }) => {
      const position = world.actorPosition(event.sourceId, { maxAgeMs: 1200 });
      if (position.kind === "available" && position.observation.elapsedMs >= capture.castEnd) {
        return undefined;
      }
      return { actorIds: [event.sourceId], maxAgeMs: 1000, timeoutMs: 1000 };
    },
    postRun: ({ event, world, capture, query }) => {
      const heading = positionEvidence(
        world,
        event.sourceId,
        {
          maxAgeMs: 2200,
          notBeforeMs: capture.castEnd,
          required: "heading",
        },
        query,
      )?.heading;
      if (heading === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const inward = inside(event.abilityId);
      const dir = rotate16(direction16(headingBearingRadians(heading)), inward ? 8 : 0);
      return {
        alerts: [callout(inward ? "inDirection" : "outDirection", { ...info, values: { dir } })],
      };
    },
  } satisfies EncounterTrigger<State, LandingCapture>,
  {
    id: "decay",
    eventKind: "StartsUsing",
    match: { abilityId: "A3B4", source: "Wolf of Wind" },
    postRun: ({ event, state }) => {
      const next = { ...state, decayCount: state.decayCount + 1 };
      if (next.decayCount !== 2 || typeof event.x !== "number" || typeof event.y !== "number") {
        return { state: next };
      }
      const dir = direction({ x: event.x, y: event.y });
      if (!diagonal(dir)) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [
          callout(dir === "NE" || dir === "SW" ? "clockwise" : "counterclockwise", {
            ...info,
            durationMs: 6000,
          }),
        ],
      };
    },
  },
  {
    id: "gale-count",
    eventKind: "Tether",
    match: { id: "0039" },
    updateState: ({ event, state, world }) => ({
      ...state,
      galeCount: state.galeCount + 1,
      galePersonal: state.galePersonal || world.player.matches(event.targetId),
    }),
  },
  {
    id: "gale-tether",
    eventKind: "Tether",
    match: { id: "0039" },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    request: ({ event, world }) =>
      world.actorPosition(event.sourceId, { maxAgeMs: 2000 }).kind === "available"
        ? undefined
        : { actorIds: [event.sourceId], maxAgeMs: 1000, timeoutMs: 1000 },
    postRun: ({ event, world, query }) => {
      const sample = world.actorPosition(event.sourceId, { maxAgeMs: 2000 });
      const point =
        query?.kind === "positions"
          ? query.positions.find(({ actorId }) => world.actor(event.sourceId).matches(actorId))
          : undefined;
      const position =
        point ?? (sample.kind === "available" ? sample.observation.event : undefined);
      const dir = position === undefined ? undefined : direction(position);
      return dir === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout("galeTether", { ...info, values: { dir: rotate8(dir, 4) } })] };
    },
  },
  {
    id: "gale-towers",
    eventKind: "Tether",
    match: { id: "0039" },
    condition: ({ state }) => state.galeCount === 4 && !state.galePersonal,
    alert: callout("galeTowers", info),
  },
  {
    id: "towerfall",
    eventKind: "StartsUsingExtra",
    match: { id: "A3C5" },
    suppressMs: 1000,
    postRun: ({ event, state }) => {
      const heading = direction8(headingBearingRadians(event.heading));
      const northSouth = nearTower(event.y) ? "NS" : null;
      const axis = nearTower(event.x) ? "EW" : northSouth;
      if (!diagonal(heading)) {
        return {
          state: { ...state, towerAxis: axis, diagonal: null },
          diagnostic: "insufficientEvidence",
        };
      }
      const first = heading === "NE" || heading === "SW" ? "SE" : "NE";
      return {
        state: { ...state, towerAxis: axis, diagonal: first === "SE" ? "SENW" : "NESW" },
        alerts: [
          callout("towerfall", {
            ...info,
            durationMs: 15000,
            values: { first, second: rotate8(first, 4) },
          }),
        ],
      };
    },
  },
  {
    id: "crossing-collect",
    eventKind: "ActorControlExtra",
    match: control,
    condition: ({ state, event }) =>
      state.phase === "one" && state.crossing.length < 2 && !state.crossing.includes(event.id),
    updateState: ({ event, state }) => ({ ...state, crossing: [...state.crossing, event.id] }),
  },
  {
    id: "crossing-safe",
    eventKind: "ActorControlExtra",
    match: control,
    condition: ({ state, event }) =>
      state.phase === "one" && state.crossing.length === 2 && state.crossing.at(-1) === event.id,
    suppressMs: 1000,
    request: ({ state, world }) => {
      const missing = state.crossing.filter(
        (id) => world.actorPosition(id, { maxAgeMs: 2000 }).kind !== "available",
      );
      return missing.length === 0
        ? undefined
        : { actorIds: missing, maxAgeMs: 1000, timeoutMs: 1000 };
    },
    postRun: ({ state, world, query }) => {
      const points = state.crossing.flatMap((id) => {
        const sample = world.actorPosition(id, { maxAgeMs: 3000 });
        const point =
          query?.kind === "positions"
            ? query.positions.find(({ actorId }) => world.actor(id).matches(actorId))
            : undefined;
        const position =
          point ?? (sample.kind === "available" ? sample.observation.event : undefined);
        return position?.heading === undefined ? [] : [{ ...position, heading: position.heading }];
      });
      const fangs = points.filter(({ heading }) =>
        diagonal(direction8(headingBearingRadians(heading))),
      );
      const dir =
        points.length === 2 && fangs.length === 1 && fangs[0] !== undefined
          ? safeCorner(fangs[0], state)
          : undefined;
      return dir === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout("direction", { ...info, values: { dir } })] };
    },
  },
] satisfies EncounterTriggers<State>;

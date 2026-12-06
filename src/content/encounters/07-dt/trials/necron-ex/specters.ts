import {
  type EncounterTriggers,
  type Point2,
  type RuleContext,
  bearingRadians,
  callout,
  direction8,
  positionLookup,
} from "$src/content/api";

import type { SpecterRow, State } from "./state";

const rows = ["north", "middle", "south"] as const;
const center = { x: 100, y: 100 };
const specterPosition = positionLookup({ maxAgeMs: 30000 });

function specterRow(y: number): SpecterRow {
  if (y < 99) {
    return "north";
  }
  return y > 101 ? "south" : "middle";
}

function circleAdvice(state: RuleContext<"StartsUsing", State>["state"], point: Point2) {
  const bearing = bearingRadians(center, point);
  const direction =
    Math.abs(point.x - center.x) < 1 || bearing === undefined ? "middle" : direction8(bearing);
  const [hand] = state.specterRows;
  const base = { severity: "info", durationMs: 6500 } as const;
  const outerRow = point.y < 99 ? "north" : "south";
  const circleRow = direction === "middle" ? "middle" : outerRow;
  if (hand === circleRow && state.circleCasts === 2) {
    return { alerts: [callout("circleThenDodge", { ...base, values: { direction } })] };
  }
  if (hand === circleRow && state.circleCasts === 3) {
    return { alerts: [callout("waitThenCircle", { ...base, values: { direction } })] };
  }
  if (state.circleCasts <= 6 || state.circleCasts === 8) {
    return { alerts: [callout("circle." + direction, base)] };
  }
  if (hand === undefined || state.specterRows.length > 2) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  const outerDirection = point.y < 100 ? "N" : "S";
  const toward = hand === "middle" ? outerDirection : "middle";
  return {
    state: { ...state, specterRows: [] },
    alerts: [callout("circleLean", { ...base, values: { direction, toward } })],
  };
}

const specterTriggers = [
  {
    id: "mass-macabre-specter-progress",
    eventKind: "ActionEffect",
    match: { abilityId: "AE33", source: "Necron" },
    // This hit follows two Specter casts and five circles on every route.
    updateState: ({ state }) => ({
      ...state,
      specterCasts: Math.max(state.specterCasts, 2),
      circleCasts: Math.max(state.circleCasts, 5),
    }),
  },
  {
    id: "looming-specter-collect",
    eventKind: "Tether",
    match: { id: "0066" },
    delayMs: 300,
    postRun: ({ event, state, world }) => {
      const position = specterPosition.sample(world, event.sourceId);
      return position === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { state: { ...state, specterRows: [...state.specterRows, specterRow(position.y)] } };
    },
  },
  {
    id: "specter-count",
    eventKind: "StartsUsing",
    match: { abilityId: "AE3E" },
    updateState: ({ state }) => ({ ...state, specterCasts: state.specterCasts + 1 }),
  },
  {
    id: "specter-first",
    eventKind: "StartsUsing",
    match: { abilityId: "AE3E" },
    condition: ({ state }) => state.specterCasts === 1,
    delayMs: 1000,
    postRun: ({ state }) => {
      const safe = rows.filter((row) => !state.specterRows.includes(row));
      const row = safe[0];
      const next = { ...state, specterRows: [] };
      if (safe.length !== 1 || row === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [callout("specterSpread", { severity: "info", values: { row } })],
      };
    },
  },
  {
    id: "circle-of-lives",
    eventKind: "StartsUsing",
    match: { abilityId: "AE38" },
    updateState: ({ state }) => ({ ...state, circleCasts: state.circleCasts + 1 }),
    delayMs: 200,
    postRun: ({ event, state, world }) => {
      const point = specterPosition.sample(world, event.sourceId);
      return point === undefined
        ? { diagnostic: "insufficientEvidence" }
        : circleAdvice(state, point);
    },
  },
] satisfies EncounterTriggers<State>;

export { specterTriggers };

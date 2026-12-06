import { callout, hasCoordinate, isYou } from "$src/content/api";

import type { Trigger } from "./settings";
import {
  type Classical,
  type ConceptColor,
  type ConceptPair,
  type ConceptSpot,
  type State,
  markerId,
  pallas,
} from "./state";

const orders = {
  xsct: ["cross", "square", "circle", "triangle"],
  cxts: ["circle", "cross", "triangle", "square"],
  ctsx: ["circle", "triangle", "square", "cross"],
  ctxs: ["circle", "triangle", "cross", "square"],
  tcxs: ["triangle", "circle", "cross", "square"],
} as const satisfies Record<string, readonly ConceptPair[]>;
const markers = new Map<number, ConceptPair>([
  [0x016f, "circle"],
  [0x0170, "triangle"],
  [0x0171, "square"],
  [0x0172, "cross"],
]);
const conceptColors = new Map<string, ConceptColor>([
  ["16183", "red"],
  ["16184", "blue"],
  ["16185", "yellow"],
]);
const startingColumns = ["outsideWest", "insideWest", "insideEast", "outsideEast"] as const;
const startingRows = ["northRow", "middleRow", "southRow"] as const;
const opposite = { N: "S", E: "W", S: "N", W: "E" } as const;
const inClassical = (state: Readonly<State>) =>
  state.phase === "classical1" || state.phase === "classical2";

function neighbors(index: number) {
  const column = index % 4;
  const row = Math.floor(index / 4);
  const adjacent: { index: number; lean: ConceptSpot["lean"] }[] = [];
  if (row > 0) {
    adjacent.push({ index: index - 4, lean: "N" });
  }
  if (column < 3) {
    adjacent.push({ index: index + 1, lean: "E" });
  }
  if (row < 2) {
    adjacent.push({ index: index + 4, lean: "S" });
  }
  if (column > 0) {
    adjacent.push({ index: index - 1, lean: "W" });
  }
  return adjacent;
}

function findSpot(classical: Readonly<Classical>, column: number) {
  const blueCells = [column, column + 4, column + 8].filter(
    (index) => classical.board[index] === "blue",
  );
  const [blue] = blueCells;
  if (blue === undefined || blueCells.length !== 1) {
    return null;
  }
  const required = classical.debuff === "alpha" ? "red" : "yellow";
  const adjacent = neighbors(blue).filter(({ index }) => classical.board[index] === required);
  if (adjacent.length === 1 && adjacent[0] !== undefined) {
    return { column, row: Math.floor(blue / 4), lean: adjacent[0].lean };
  }
  const unique = adjacent.filter(
    ({ index }) =>
      !neighbors(index).some(
        (cell) => cell.index !== blue && classical.board[cell.index] === "blue",
      ),
  );
  const [candidate] = unique;
  return candidate === undefined || unique.length !== 1
    ? null
    : { column, row: Math.floor(blue / 4), lean: candidate.lean };
}

function locationCue(
  spot: ConceptSpot,
  kind: "classicalFirst" | "classicalInitial" | "classicalFinal",
  durationMs: number,
) {
  const column = startingColumns[spot.column];
  const row = startingRows[spot.row];
  if (column === undefined || row === undefined) {
    return [];
  }
  return [
    callout(kind, {
      severity: kind === "classicalInitial" ? "info" : "alert",
      durationMs,
      values: { column, row, lean: spot.lean },
    }),
  ];
}

function invert(spot: ConceptSpot): ConceptSpot {
  return { column: 3 - spot.column, row: 2 - spot.row, lean: opposite[spot.lean] };
}

const chooseSpot = {
  id: "classical-location",
  eventKind: "StartsUsing",
  match: { abilityId: "8331", source: pallas },
  delayMs: 8500,
  task: { policy: "keepPending", cancelOn: { triggerId: "pallas-phase" } },
  postRun: ({ state, context }) => {
    const { pair, debuff, board, round } = state.classical;
    if (pair === null || debuff === null || Object.keys(board).length !== 12) {
      return {};
    }
    const order = context.options.classicalConceptsPairOrder;
    if (order === "shapeAndDebuff") {
      return {
        alerts: [
          callout("classicalShape", {
            durationMs: round === 1 ? 12000 : 7000,
            values: { pair, debuff },
          }),
        ],
      };
    }
    const pickedColumn = orders[order].findIndex((assignedPair) => assignedPair === pair);
    const noFlip = round === 2 && context.options.classicalConcepts2ActualNoFlip;
    const spot = findSpot(state.classical, noFlip ? 3 - pickedColumn : pickedColumn);
    if (spot === null) {
      return { diagnostic: "insufficientEvidence" };
    }
    const next = { ...state, classical: { ...state.classical, spot } };
    if (noFlip) {
      return { state: next, alerts: locationCue(invert(spot), "classicalFinal", 7000) };
    }
    return {
      state: next,
      alerts:
        round === 1
          ? locationCue(spot, "classicalFirst", 12000)
          : locationCue(spot, "classicalInitial", 7000),
    };
  },
} satisfies Trigger;

export const classicalTriggers = [
  {
    id: "classical-marker",
    eventKind: "headMarker",
    condition: ({ state, world, event }) =>
      inClassical(state) && world.player.matches(event.targetId),
    updateState: ({ state, event }) => {
      const marker = markerId(state, event.markerId);
      const pair = marker === undefined ? undefined : markers.get(marker);
      return pair === undefined ? state : { ...state, classical: { ...state.classical, pair } };
    },
  },
  {
    id: "classical-debuff",
    eventKind: "GainsEffect",
    match: { effectId: ["DE8", "DE9"] },
    condition: ({ state, world, event }) =>
      inClassical(state) && world.player.matches(event.targetId),
    updateState: ({ state, event }) => ({
      ...state,
      classical: { ...state.classical, debuff: event.effectId === "DE8" ? "alpha" : "beta" },
    }),
  },
  {
    id: "classical-board",
    eventKind: "AddedCombatant",
    match: { npcBaseId: ["16183", "16184", "16185"] },
    condition: ({ state }) => inClassical(state),
    updateState: ({ state, event }) => {
      const { x, y } = event;
      const color = conceptColors.get(event.npcBaseId);
      if (color === undefined || !hasCoordinate(x) || !hasCoordinate(y)) {
        return state;
      }
      const column = Math.max(0, Math.min(3, Math.round((x - 88) / 8)));
      const row = Math.max(0, Math.min(2, Math.round((y - 84) / 8)));
      const board = { ...state.classical.board, [row * 4 + column]: color };
      return { ...state, classical: { ...state.classical, board } };
    },
  },
  chooseSpot,
  {
    id: "classical-inversion",
    eventKind: "StartsUsing",
    match: { abilityId: "8336", source: pallas },
    condition: ({ state, context }) =>
      state.phase === "classical2" &&
      !context.options.classicalConcepts2ActualNoFlip &&
      context.options.classicalConceptsPairOrder !== "shapeAndDebuff",
    postRun: ({ state }) => {
      const { spot } = state.classical;
      return spot === null ? {} : { alerts: locationCue(invert(spot), "classicalFinal", 9700) };
    },
  },
  {
    id: "palladian-ray-first",
    eventKind: "LosesEffect",
    match: { effectId: "E04" },
    condition: (context) => context.state.phase === "classical1" && isYou(context),
    postRun: ({ state }) => {
      const { debuff } = state.classical;
      return {
        alerts: [
          callout("classicalBaitFirst", {
            durationMs: 8000,
            values: { debuff: debuff ?? "unknown" },
          }),
        ],
      };
    },
  },
  {
    id: "palladian-ray-second",
    eventKind: "Tether",
    match: { id: "0001", source: ["Concept of Fire", "Concept of Earth"] },
    condition: (context) => context.state.phase === "classical2" && isYou(context),
    postRun: ({ state }) => ({
      alerts: [
        callout("classicalBaitSecond", { values: { debuff: state.classical.debuff ?? "unknown" } }),
      ],
    }),
  },
  {
    id: "palladian-ray-follow-up",
    eventKind: "ActionEffect",
    match: { abilityId: "8323", source: pallas },
    delayMs: 2500,
    suppressMs: 1000,
    task: { policy: "keepPending", cancelOn: { triggerId: "pallas-phase" } },
    postRun: ({ state }) => ({
      alerts: [callout(state.phase === "classical2" ? "moveAvoidShapes" : "moveAway")],
    }),
  },
] satisfies readonly Trigger[];

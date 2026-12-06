import {
  type EncounterTriggers,
  type RuleContext,
  callout,
  hasCoordinate,
  isYou,
  onCast,
  responses,
} from "$src/content/api";
import { sortBy } from "es-toolkit";

import { type Dive, type Move, type Side, type State, markerId, markers, nidhogg } from "./state";

const numberByMarker = new Map<number, 1 | 2 | 3>([
  [markers.dotOne, 1],
  [markers.dotTwo, 2],
  [markers.dotThree, 3],
]);
const directionStatuses = ["AC3", "AC4", "AC5"] as const;
const directions = new Map<string, Dive["direction"]>([
  ["AC3", "circle"],
  ["AC4", "up"],
  ["AC5", "down"],
]);
const darkJumps = { abilityId: ["670E", "670F", "6710"], source: nidhogg } as const;
const positions1and3: readonly Side[] = ["west", "middle", "east"];
const positions2: readonly Side[] = ["west", "east"];

function arrowGroup(durationMs: number): 1 | 2 | 3 {
  if (durationMs < 15000) {
    return 1;
  }
  return durationMs < 25000 ? 2 : 3;
}

function hasArrows(state: State, number: number) {
  return Object.values(state.dives).some(({ arrowGroup: wave }) => wave === number);
}

function mine({ state, world }: Pick<RuleContext, "world"> & { state: State }) {
  return world.player.id === undefined ? undefined : state.dives[world.player.id];
}

function inOutOnly(inOut: Move, severity: "info" | "alert", durationMs = 3000) {
  if (inOut === "unknown") {
    return [];
  }
  const key = inOut === "in" ? "global.getIn" : "global.getOut";
  return [callout(key, { severity, durationMs })];
}

function gnashLashKey(
  state: State,
  own: Dive | undefined,
  previous: Side | undefined,
  wave: number,
) {
  const number = own?.number;
  if (own === undefined || number === undefined) {
    return undefined;
  }
  if (wave === 2 && number === 1 && (previous === "east" || previous === "west")) {
    return "baitStackInOut";
  }
  if ((wave === 1 && number !== 1) || (wave === 2 && number !== 3)) {
    return "stackInOut";
  }
  if (number === 2 || own.direction === undefined) {
    return undefined;
  }
  if (!hasArrows(state, number)) {
    return `circlesDive${number}`;
  }
  const dir = { circle: "south", up: "upArrow", down: "downArrow" }[own.direction];
  return `${dir}Dive${number}`;
}

function followupKey(state: State, own: Dive | undefined, previous: Side | undefined) {
  const number = own?.number;
  // The wheel and Eye resolve almost together. The observed cast start gives the upcoming stack
  // number without depending on which action-effect packet arrives first.
  const eyeOfTyrant = state.pendingEye;
  if (eyeOfTyrant === 2 && (number === 2 || (number === 1 && previous === "middle"))) {
    return "inOutAndBait";
  }
  if (eyeOfTyrant !== 1) {
    return undefined;
  }
  if (number === 3) {
    return "inOutAndBait";
  }
  if (own === undefined || number !== 2 || own.direction === undefined) {
    return undefined;
  }
  if (!hasArrows(state, number)) {
    return "circlesDive2";
  }
  const mapped = { circle: undefined, up: "upArrowDive2", down: "downArrowDive2" };
  return mapped[own.direction];
}

function soakTowerKey(state: State, own: Dive, wave: number, previous: Side | undefined) {
  if (wave === 1 && own.number === 3) {
    if (own.direction === "circle") {
      return hasArrows(state, 3) ? "southTower1" : "circleTowers1";
    }
    if (own.direction === "up" || own.direction === "down") {
      return own.direction === "up" ? "upArrowTower1" : "downArrowTower1";
    }
    return "unknownTower";
  }
  if (wave !== 2 || own.number === 3) {
    return undefined;
  }
  if (own.number === 1 && previous === "middle") {
    return "southTower3";
  }
  if (own.number === 2 && (previous === "east" || previous === "west")) {
    return previous === "west" ? "westTower3" : "eastTower3";
  }
  return own.number === 2 || previous === undefined ? "unknownTower" : undefined;
}

function divePositions(state: State) {
  return Object.entries(state.dives).flatMap(([id, dive]) =>
    dive.x === undefined ? [] : [{ id, x: dive.x }],
  );
}

export const diveTriggers: EncounterTriggers<State> = [
  {
    id: "dive-numbers",
    eventKind: "headMarker",
    condition: ({ state }) => state.phase === "nidhogg",
    postRun: (context) => {
      const { state, event, world } = context;
      const marker = markerId(context);
      const num = marker === undefined ? undefined : numberByMarker.get(marker);
      if (num === undefined) {
        return {};
      }
      return {
        state: {
          ...state,
          dives: {
            ...state.dives,
            [event.targetId]: { ...state.dives[event.targetId], number: num },
          },
        },
        alerts: world.player.matches(event.targetId)
          ? [
              callout(num === 1 ? "diveNumber.num1" : "diveNumber.stackNorthNum", {
                severity: "info",
                values: { num },
              }),
            ]
          : [],
      };
    },
  },
  {
    id: "dive-direction-collect",
    eventKind: "GainsEffect",
    match: { effectId: directionStatuses },
    updateState: ({ state, event }) => {
      const direction = directions.get(event.effectId);
      if (direction === undefined) {
        return state;
      }
      const dive = state.dives[event.targetId];
      const arrow = direction === "circle" ? {} : { arrowGroup: arrowGroup(event.durationMs) };
      return {
        ...state,
        dives: { ...state.dives, [event.targetId]: { ...dive, ...arrow, direction } },
      };
    },
  },
  {
    id: "dive-direction",
    eventKind: "GainsEffect",
    match: { effectId: directionStatuses },
    condition: isYou,
    delayMs: 500,
    guard: ({ state }) => state.phase === "nidhogg",
    postRun: (context) => {
      const own = mine(context);
      const num = own?.number;
      if (own === undefined || num === undefined || own.direction === undefined) {
        return {};
      }
      const dir = own.direction;
      const circle = hasArrows(context.state, num) ? "circleWithArrows" : "circleAllCircles";
      const key = dir === "circle" ? circle : `${dir}Arrow`;
      return { alerts: [callout(`diveDir.${key}`, { durationMs: 5000, values: { num } })] };
    },
  },
  {
    id: "gnash-and-lash",
    eventKind: "StartsUsing",
    match: { abilityId: ["6712", "6713"], source: nidhogg },
    postRun: (context) => {
      const { state, event, world } = context;
      const inout = event.abilityId === "6712" ? "out" : "in";
      const previous =
        world.player.id === undefined ? undefined : state.previousDive[world.player.id];
      // Each wheel cast starts an Eye cycle, even if the previous Eye hit is unobserved.
      const wave = Math.max(state.pendingEye, state.eyeOfTyrant) + 1;
      const key = gnashLashKey(state, mine(context), previous, wave);
      return {
        state: { ...state, inOut: inout, pendingEye: wave },
        alerts:
          key === undefined
            ? inOutOnly(inout, "alert", 5000)
            : [callout(`gnashLash.${key}`, { durationMs: 5000, values: { inout } })],
      };
    },
  },
  {
    id: "lash-gnash-followup",
    eventKind: "ActionExecution",
    match: { abilityId: ["6715", "6716"], source: nidhogg },
    suppressMs: 6000,
    postRun: (context) => {
      const { state, event, world } = context;
      const inout = event.abilityId === "6715" ? "in" : "out";
      const previous =
        world.player.id === undefined ? undefined : state.previousDive[world.player.id];
      const key = followupKey(state, mine(context), previous);
      return {
        state: { ...state, inOut: inout },
        alerts:
          key === undefined
            ? inOutOnly(inout, "info")
            : [callout(`gnashLashFollow.${key}`, { values: { inout } })],
      };
    },
  },
  {
    id: "dive-position-collect",
    eventKind: "ActionEffect",
    match: darkJumps,
    updateState: ({ state, event }) => {
      const x = event.targetSnapshot.x;
      if (!hasCoordinate(x)) {
        return state;
      }
      return {
        ...state,
        dives: { ...state.dives, [event.targetId]: { ...state.dives[event.targetId], x } },
      };
    },
  },
  {
    id: "after-eye-of-tyrant",
    eventKind: "ActionExecution",
    match: { abilityId: "6714", source: nidhogg },
    suppressMs: 1000,
    postRun: (context) => {
      const { state, world } = context;
      const wave = Math.max(state.pendingEye, state.eyeOfTyrant + 1);
      const next = { ...state, eyeOfTyrant: wave };
      const own = mine(context);
      if (own?.number === undefined) {
        return { state: next };
      }
      const previous =
        world.player.id === undefined ? undefined : state.previousDive[world.player.id];
      const key = soakTowerKey(state, own, wave, previous);
      const showNormal = wave !== 2;
      const inout = state.inOut;
      const fallback = showNormal ? inOutOnly(inout, "info") : [];
      return {
        state: next,
        alerts:
          key === undefined
            ? fallback
            : [callout(`postStack.${key}`, { severity: "info", values: { inout } })],
      };
    },
  },
  {
    id: "dive-tower-wave",
    eventKind: "ActionExecution",
    match: darkJumps,
    delayMs: 200,
    suppressMs: 1000,
    guard: ({ state }) => state.phase === "nidhogg",
    postRun: (context) => {
      const { state, world } = context;
      const wave = state.diveWave + 1;
      const spots = wave === 2 ? positions2 : positions1and3;
      const positions = sortBy(divePositions(state), ["x"]);
      const previousDive = { ...state.previousDive };
      if (positions.length === spots.length) {
        for (const [i, { id }] of positions.entries()) {
          const side = spots[i];
          if (side !== undefined) {
            previousDive[id] = side;
          }
        }
      }
      const dives = Object.fromEntries(
        Object.entries(state.dives).map(([id, { x: _x, ...assignment }]) => [id, assignment]),
      );
      const next = { ...state, diveWave: wave, dives, previousDive };
      if (wave !== 2 || mine(context)?.number !== 1) {
        return { state: next };
      }
      const previous = world.player.id === undefined ? undefined : previousDive[world.player.id];
      const names = { west: "northwestTower2", east: "northeastTower2", middle: undefined };
      const key = previous === undefined ? "unknownTower" : names[previous];
      return { state: next, alerts: key === undefined ? [] : [callout(`postDive.${key}`)] };
    },
  },
  {
    id: "single-darkdragon-tower",
    eventKind: "ActionEffect",
    match: { abilityId: "6711", source: nidhogg },
    condition: isYou,
    suppressMs: 1000,
    postRun: (context) => {
      const { state } = context;
      const stackAfterGeirskogul = mine(context)?.number !== undefined && state.diveWave === 2;
      return {
        state: { ...state, waitingGeirskogul: true, stackAfterGeirskogul },
        alerts: stackAfterGeirskogul ? [] : [callout("singleTower.text", { severity: "info" })],
      };
    },
  },
  {
    id: "geirskogul-move",
    eventKind: "StartsUsing",
    match: { abilityId: "670A", source: nidhogg },
    condition: ({ state }) => state.waitingGeirskogul,
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: { ...state, waitingGeirskogul: false, stackAfterGeirskogul: false },
      alerts: state.stackAfterGeirskogul
        ? [callout("geirskogul.stackInOut", { severity: "info", values: { inout: state.inOut } })]
        : [callout("global.moveAway", { severity: "info" })],
    }),
  },
  onCast("drachenlance", { abilityId: "670C", source: nidhogg }, responses.getBehind()),
];

import {
  type EncounterDefinition,
  type RuleContext,
  beforeCastEnds,
  beforeEffectExpires,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { type PredationSide, type State, source } from "./state";
import { tileTriggers } from "./tiles";

const cellsDurations = [8600, 10600, 12500, 14400, 16400, 18300, 20200, 22200] as const;
const exchangeMarkers = new Map([
  [0x0163, "global.stackOnYou"],
  [0x0167, "global.stackOnYou"],
  [0x0169, "global.stackOnYou"],
  [0x0164, "spreadCorner"],
  [0x0165, "spreadCorner"],
  [0x016a, "spreadCorner"],
  [0x0166, "stackDonut"],
  [0x0168, "stackDonut"],
  [0x016e, "stackDonut"],
]);
const morphs = ["D48", "CF3"] as const;
const predations = ["787A", "787B"] as const;
const exocleavers = ["7869", "786B"] as const;

function baitOrder(durationMs: number) {
  if (durationMs <= 8000) {
    return 2;
  }
  if (durationMs <= 12000) {
    return 3;
  }
  if (durationMs <= 16000) {
    return 4;
  }
  return 1;
}

function marker({ state, event, world }: RuleContext<"headMarker", State>) {
  const number = Number.parseInt(event.markerId, 16);
  const markerOffset = state.markerOffset ?? number - 0x013e;
  const next = { ...state, markerOffset };
  if (!world.player.matches(event.targetId)) {
    return { state: next };
  }
  const corrected = number - markerOffset;
  const cell = corrected - 0x004f;
  const durationMs = cellsDurations[cell];
  if (durationMs !== undefined) {
    return {
      state: next,
      alerts: [callout("cellNumber", { durationMs, values: { num: cell + 1 } })],
    };
  }
  const exchange = exchangeMarkers.get(corrected);
  return {
    state: next,
    alerts: exchange === undefined ? [] : [callout(exchange, { severity: "info" })],
  };
}

function choros({ event, state }: RuleContext<"StartsUsing", State>) {
  const frontBack = event.abilityId === "7883";
  const tile = frontBack ? state.frontBackTile : state.sideTile;
  if (state.poly === 5 && tile !== null) {
    return { alerts: [callout(frontBack ? "frontBackTile" : "sidesTile", { values: { tile } })] };
  }
  return { alerts: [callout(frontBack ? "frontBack" : "global.sides")] };
}

function spheres({ state, world }: RuleContext<"StartsUsing", State>) {
  const spread = state.darkSpheres.some((id) => world.player.matches(id));
  const side = state.cachexiaSafeSide;
  const alert =
    side === null
      ? callout(spread ? "global.spread" : "global.stackMarker")
      : callout(spread ? "sphereSpread" : "sphereStack", { values: { side } });
  return { state: { ...state, darkSpheres: [] }, alerts: [alert] };
}

export const encounter = defineEncounter({
  id: "ew-raid-p6s",
  zoneId: "43C",
  initialState: (): State => ({
    markerOffset: null,
    cellCount: 0,
    exocleaverSeen: false,
    poly: 0,
    polyAction: null,
    tiles: {},
    tileActors: [],
    frontBackTile: null,
    sideTile: null,
    cachexiaSafeSide: null,
    predationSide: null,
    predationDurationMs: null,
    predationCount: 0,
    darkSpheres: [],
  }),
  triggers: [
    onCast("raidwide", { abilityId: "7860", source }, responses.aoe()),
    onCast("chelic-synergy", { abilityId: "788A", source }, responses.sharedTankBuster()),
    onCast("synergy", { abilityId: "7887", source }, callout("splitBusters")),
    {
      id: "exocleaver-groups",
      eventKind: "StartsUsing",
      match: { abilityId: exocleavers, source },
      condition: ({ state }) => !state.exocleaverSeen,
      updateState: ({ state }) => ({ ...state, exocleaverSeen: true }),
      alert: callout("global.healerGroups"),
    },
    {
      id: "exocleaver-move",
      eventKind: "ActionEffect",
      match: { abilityId: exocleavers, source },
      suppressMs: 4000,
      response: responses.moveAway(),
    },
    {
      id: "polyominoid-groups",
      eventKind: "StartsUsing",
      match: { abilityId: "7892", source },
      condition: ({ state }) => state.poly === 3,
      suppressMs: 1000,
      alert: callout("global.healerGroups"),
    },
    {
      id: "choros-ixou",
      eventKind: "StartsUsing",
      match: { abilityId: ["7883", "7881"], source },
      postRun: choros,
    },
    { id: "marker-assignments", eventKind: "headMarker", postRun: marker },
    {
      id: "pathogenic-cells-counter",
      eventKind: "ActionEffect",
      match: { abilityId: "7865", source },
      suppressMs: 1000,
      postRun: ({ state }) => {
        const cellCount = state.cellCount + 1;
        return {
          state: { ...state, cellCount },
          alerts: [
            callout("cellCounter", {
              severity: "info",
              durationMs: 1500,
              speechKey: undefined,
              values: { num: cellCount },
            }),
          ],
        };
      },
    },
    onCast("dark-dome-bait", { abilityId: "788B", source }, callout("baitCircles")),
    {
      id: "dark-dome-move",
      eventKind: "ActionEffect",
      match: { abilityId: "788B", source },
      suppressMs: 1000,
      response: responses.moveAway(),
    },
    {
      id: "cachexia-start",
      eventKind: "ActionExecution",
      match: { abilityId: "7876", source },
      updateState: ({ state }) => ({
        ...state,
        cachexiaSafeSide: null,
        predationSide: null,
        predationDurationMs: null,
        predationCount: 0,
      }),
    },
    {
      id: "predation-side",
      eventKind: "GainsEffect",
      match: { effectId: ["CF7", "CF8"] },
      condition: isYou,
      updateState: ({ state, event }) => ({
        ...state,
        predationSide: event.effectId === "CF7" ? "left" : "right",
      }),
    },
    {
      id: "predation-bait-order",
      eventKind: "GainsEffect",
      match: { effectId: "CF9" },
      condition: isYou,
      updateState: ({ state, event }) => ({
        ...state,
        predationDurationMs: event.durationMs,
        predationCount: 0,
      }),
      delayMs: 100,
      task: { policy: "replacePending" },
      postRun: ({ state, event }) => {
        const { predationSide: side } = state;
        if (side === null) {
          return { diagnostic: "insufficientEvidence" };
        }
        const { durationMs } = event;
        return {
          alerts: [
            callout("baitOrder", {
              severity: "info",
              durationMs: durationMs > 16000 ? durationMs - 3800 : durationMs + 12300,
              values: { side, num: baitOrder(durationMs) },
            }),
          ],
        };
      },
    },
    {
      id: "predation-first-in",
      eventKind: "StartsUsing",
      match: { abilityId: "7878", source },
      condition: ({ state }) => (state.predationDurationMs ?? 0) > 16000,
      delayMs: beforeCastEnds(4000),
      alert: callout("inBait.1", { severity: "info" }),
    },
    {
      id: "predation-next-in",
      eventKind: "ActionExecution",
      match: { abilityId: predations, source },
      suppressMs: 1000,
      postRun: ({ state }) => {
        const predationCount = state.predationCount + 1;
        const num = state.predationDurationMs === null ? 0 : baitOrder(state.predationDurationMs);
        return {
          state: { ...state, predationCount },
          alerts:
            num === predationCount + 1 ? [callout(`inBait.${num}`, { durationMs: 4000 })] : [],
        };
      },
    },
    {
      id: "predation-out",
      eventKind: "ActionEffect",
      match: { abilityId: predations, source },
      condition: ({ state, event, world }) =>
        state.predationDurationMs !== null &&
        state.predationDurationMs <= 12000 &&
        isYou({ event, world }),
      suppressMs: 1000,
      alert: callout("out", { severity: "info" }),
    },
    {
      id: "ptera-ixou",
      eventKind: "StartsUsing",
      match: { abilityId: "787C", source },
      condition: ({ state }) => state.poly !== 6,
      postRun: ({ state }) => {
        const side: PredationSide | null = state.predationSide;
        return side === null
          ? { diagnostic: "insufficientEvidence" }
          : { alerts: [callout("predationSide", { severity: "info", values: { side } })] };
      },
    },
    {
      id: "transmission-instant",
      eventKind: "GainsEffect",
      match: { effectId: morphs },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [
          callout(event.effectId === "D48" ? "laterFront" : "laterRear", { severity: "info" }),
        ],
      }),
    },
    {
      id: "transmission-reminder",
      eventKind: "GainsEffect",
      match: { effectId: morphs },
      condition: isYou,
      delayMs: beforeEffectExpires(3000),
      task: { policy: "replacePending" },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.effectId === "D48" ? "frontCleave" : "rearCleave", { severity: "info" }),
        ],
      }),
    },
    {
      id: "collect-dark-sphere",
      eventKind: "StartsUsing",
      match: { abilityId: "7880", source },
      updateState: ({ state, event }) => ({
        ...state,
        darkSpheres: [...state.darkSpheres, event.targetId],
      }),
    },
    {
      id: "dark-sphere",
      eventKind: "StartsUsing",
      match: { abilityId: "7880", source },
      delayMs: 500,
      suppressMs: 1000,
      postRun: spheres,
    },
    ...tileTriggers,
  ],
} satisfies EncounterDefinition<State>);

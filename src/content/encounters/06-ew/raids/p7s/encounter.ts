import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { type HarvestGroup, fruitTriggers } from "./fruit";
import { type State, source } from "./state";

const purgationEffects = ["CEE", "D3F", "D40", "D41", "CEF", "D42", "D43", "D44"] as const;
const spreadEffects = new Set<string>(purgationEffects.slice(0, 4));
// Holy III and Aero III land together every 15 seconds during Purgation.
const purgationImpactGroupMs = 1000;
const firstMarker = 0x013e;
const reminderMarker = 0x00a6;

function correctedMarker({ state, event }: RuleContext<"headMarker", State>) {
  const value = Number.parseInt(event.markerId, 16);
  return value - (state.markerOffset ?? value - firstMarker);
}

function purgationSlot(durationMs: number) {
  const cutoffs = [11000, 26000, 41000, 56000];
  return cutoffs.findIndex((limit) => durationMs < limit);
}

function markerReminder({ state }: RuleContext<"headMarker", State>) {
  if (state.inPurgation) {
    // Each completed Holy III can advance past a reminder marker we missed.
    const index = Math.max(state.purgationIndex, state.purgationResolved);
    const effect = state.purgation[index];
    return {
      state: { ...state, purgationIndex: index + 1 },
      alerts:
        effect === null || effect === undefined
          ? []
          : [callout(`purgation.${effect}`, { severity: "info" })],
    };
  }
  if (state.bonds === null) {
    return {};
  }
  return {
    state: { ...state, bonds: state.bonds === "stack" ? ("spread" as const) : ("stack" as const) },
    alerts: [callout(`purgation.${state.bonds}`, { severity: "info" })],
  };
}

export const encounter = defineEncounter({
  id: "ew-raid-p7s",
  zoneId: "43E",
  initialState: (): State => ({
    fruit: 0,
    eggs: [],
    markerOffset: null,
    roots: 0,
    bonds: null,
    harvest: null,
    purgation: [null, null, null, null],
    inPurgation: false,
    purgationIndex: 0,
    purgationResolved: 0,
    purgationResolvedAtMs: null,
  }),
  triggers: [
    {
      id: "headmarker-offset",
      eventKind: "headMarker",
      condition: ({ state }) => state.markerOffset === null,
      updateState: ({ state, event }) => ({
        ...state,
        markerOffset: Number.parseInt(event.markerId, 16) - firstMarker,
      }),
    },
    {
      id: "holy-three-groups",
      eventKind: "headMarker",
      condition: (context) => correctedMarker(context) === firstMarker,
      suppressMs: 1000,
      alert: callout("global.healerGroups", { severity: "info" }),
    },
    onCast("condensed-aero", { abilityId: "7836", source }, responses.sharedTankBuster()),
    onCast("dispersed-aero", { abilityId: "7835", source }, callout("splitBusters")),
    onCast("bough-left", { abilityId: "7824", source }, responses.goLeft()),
    onCast("bough-right", { abilityId: "7823", source }, responses.goRight()),
    {
      id: "roots",
      eventKind: "StartsUsing",
      match: { abilityId: "780E", source },
      postRun: ({ state }) => {
        const roots = Math.min(state.roots + 1, 3);
        const key = roots === 2 ? "groupPlatforms" : "baitSoon";
        return {
          state: { ...state, roots },
          alerts: roots === 1 ? [] : [callout(key, { severity: "info" })],
        };
      },
    },
    onCast("aero-knockback", { abilityId: "7A0B", source }, responses.knockback()),
    {
      id: "stymphalide-knockback",
      eventKind: "Tether",
      match: { id: "0011", source: "Immature Stymphalide" },
      delayMs: 4000,
      suppressMs: 1000,
      response: responses.knockback(),
    },
    onCast(
      "spark-of-life",
      { abilityId: "7839", source },
      callout("global.bleedAoe", { severity: "info" }),
    ),
    {
      id: "inviolate-bonds",
      eventKind: "GainsEffect",
      match: { effectId: ["CEC", "D45"] },
      condition: isYou,
      postRun: ({ state, event }) => ({
        state: { ...state, bonds: event.effectId === "CEC" ? "spread" : "stack" },
        alerts: [
          callout(event.durationMs > 9000 ? "global.stackThenSpread" : "global.spreadThenStack", {
            severity: "info",
            durationMs: 20000,
          }),
        ],
      }),
    },
    {
      id: "inviolate-purgation-collect",
      eventKind: "GainsEffect",
      match: { effectId: purgationEffects },
      updateState: ({ state, event, world }) => {
        const next = {
          ...state,
          inPurgation: true,
          purgationIndex: state.inPurgation ? state.purgationIndex : 0,
        };
        if (!world.player.matches(event.targetId)) {
          return next;
        }
        const slot = purgationSlot(event.durationMs);
        if (slot < 0) {
          return next;
        }
        const purgation = [...state.purgation];
        purgation[slot] = spreadEffects.has(event.effectId) ? "spread" : "stack";
        return { ...next, purgation };
      },
    },
    {
      id: "inviolate-purgation-order",
      eventKind: "GainsEffect",
      match: { effectId: purgationEffects },
      delayMs: 500,
      suppressMs: 10000,
      postRun: ({ state }) => {
        const [first, second, third, fourth] = state.purgation;
        if (state.purgation.every((effect) => effect === null)) {
          return { diagnostic: "insufficientEvidence" };
        }
        return {
          alerts: [
            callout("purgationOrder", {
              severity: "info",
              durationMs: 55000,
              values: {
                first: first ?? "unknown",
                second: second ?? "unknown",
                third: third ?? "unknown",
                fourth: fourth ?? "unknown",
              },
            }),
          ],
        };
      },
    },
    {
      id: "purgation-resolution",
      eventKind: "ActionExecution",
      match: { abilityId: ["781B", "781C"], source },
      condition: ({ state }) =>
        state.inPurgation && state.purgationResolved < state.purgation.length,
      updateState: ({ state, nowMs }) => {
        const resolvedAt = state.purgationResolvedAtMs;
        const sameRound = resolvedAt !== null && nowMs - resolvedAt < purgationImpactGroupMs;
        return {
          ...state,
          purgationResolved: state.purgationResolved + (sameRound ? 0 : 1),
          purgationResolvedAtMs: sameRound ? resolvedAt : nowMs,
        };
      },
    },
    {
      id: "inviolate-reminders",
      eventKind: "headMarker",
      suppressMs: 1000,
      condition: (context) => correctedMarker(context) === reminderMarker,
      postRun: markerReminder,
    },
    {
      id: "light-of-life",
      eventKind: "StartsUsing",
      match: { abilityId: "78E2", source },
      delayMs: 21000,
      alert: callout("bigMiddle"),
    },
    ...fruitTriggers,
  ],
} satisfies EncounterDefinition<State, HarvestGroup>);

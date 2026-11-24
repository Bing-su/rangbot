import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  callout,
} from "$src/content/api";
import {
  moonlightCleave,
  moonlightPositionRequest,
  moonlightQuadrant,
  moonlitShadow,
} from "$src/content/encounters/07-dt/raids/moonlight-wolves";

import type { Phase, State } from "./state";

const info = { severity: "info" } as const;
const phaseIds = ["A3C8", "A3CB", "A3C1", "A471", "A477", "A478"] as const;
const phases = new Map<string, Phase>([
  ["A3C8", "adds"],
  ["A3CB", "rage"],
  ["A3C1", "moonlight"],
  ["A471", "twofold"],
  ["A477", "champion"],
  ["A478", "champion"],
]);
const elements = ["1127", "1128"] as const;
const markers = ["005D", "008B"] as const;
const shadows = ["A3E0", "A3E1"] as const;
const dashes = ["A3C2", "A3C3"] as const;
const cancelPhaseWork = { triggerId: ["phase", "phase-two"] };

function nextMoonlightCount(count: number | null, observedPull: boolean) {
  const previous = count ?? (observedPull ? 0 : null);
  return previous === null ? null : previous + 1;
}

function group(durationMs: number) {
  if (durationMs < 22000) {
    return 1;
  }
  return durationMs < 38000 ? 2 : 3;
}
export const wolves = [
  {
    id: "phase",
    eventKind: "StartsUsing",
    match: { abilityId: phaseIds, source: "Howling Blade" },
    suppressMs: 1000,
    updateState: ({ state, event }) => ({
      ...state,
      phase: phases.get(event.abilityId) ?? state.phase,
      group: 0,
      element: null,
      predation: 0,
      surges: 0,
      firstTarget: null,
      markerWave: 0,
      spread: false,
      stack: null,
      shadowCount: event.abilityId === "A3C1" ? 0 : null,
      cleaves: {},
      dash: event.abilityId === "A3C1" ? 0 : null,
      barrage: [],
      circuitStart: null,
      circuitPlatform: null,
      circuitWave: 0,
    }),
  },
  {
    id: "pack-tether",
    eventKind: "Tether",
    match: { id: ["014F", "0150"] },
    condition: ({ event, world }) => world.player.matches(event.sourceId),
    postRun: ({ event }) => ({
      alerts: [callout(event.id === "014F" ? "greenSide" : "yellowSide", info)],
    }),
  },
  {
    id: "pack-debuff",
    eventKind: "GainsEffect",
    match: { effectId: elements },
    condition: ({ event, state, world }) =>
      state.phase === "adds" && world.player.matches(event.targetId),
    postRun: ({ event, state }) => {
      const element = event.effectId === "1127" ? "Stone" : "Wind";
      const number = group(event.durationMs);
      return {
        state: { ...state, element, group: number },
        alerts: [callout("packElement", { ...info, values: { element, number } })],
      };
    },
  },
  {
    id: "pack-cleanup",
    eventKind: "LosesEffect",
    match: { effectId: elements },
    condition: ({ event, world }) => world.player.matches(event.targetId),
    updateState: ({ state }) => ({ ...state, group: 0, element: null }),
  },
  {
    id: "pack-predation",
    eventKind: "headMarker",
    match: { markerId: "0017" },
    condition: ({ state }) => state.phase === "adds",
    postRun: ({ state, event }) => {
      if (state.firstTarget === null) {
        return { state: { ...state, firstTarget: event.target } };
      }
      return {
        state: { ...state, firstTarget: null, predation: state.predation + 1 },
        alerts: [
          callout("predation", {
            ...info,
            values: { first: state.firstTarget, second: event.target },
          }),
        ],
      };
    },
  },
  {
    id: "pack-first-pop",
    eventKind: "GainsEffect",
    match: { effectId: "B7D" },
    condition: ({ state, event }) => state.phase === "adds" && event.durationMs < 2000,
    delayMs: ({ event }) => event.durationMs,
    task: { cancelOn: cancelPhaseWork },
    guard: ({ state }) => state.phase === "adds",
    suppressMs: 1000,
    postRun: ({ state }) =>
      state.element !== null && state.group === state.predation
        ? {
            alerts: [
              callout("packElement", {
                ...info,
                values: { element: state.element, number: state.group },
              }),
            ],
          }
        : {},
  },
  {
    id: "pack-surge-count",
    eventKind: "GainsEffect",
    match: { effectId: "B7D" },
    condition: ({ state, event }) => state.phase === "adds" && event.durationMs > 2000,
    suppressMs: 1000,
    updateState: ({ state }) => ({ ...state, surges: state.surges + 1 }),
  },
  {
    id: "pack-second-pop",
    eventKind: "GainsEffect",
    match: { effectId: "B7D" },
    condition: ({ state, event }) => state.phase === "adds" && event.durationMs > 2000,
    delayMs: ({ event }) => event.durationMs,
    task: { cancelOn: cancelPhaseWork },
    guard: ({ state }) => state.phase === "adds",
    suppressMs: 1000,
    postRun: ({ state }) =>
      state.element !== null && state.group === state.predation && [1, 3, 5].includes(state.surges)
        ? {
            alerts: [
              callout("packElement", {
                severity: "alarm",
                values: { element: state.element, number: state.group },
              }),
            ],
          }
        : {},
  },
  {
    id: "stack-spread-collect",
    eventKind: "headMarker",
    match: { markerId: markers },
    condition: ({ state }) => state.phase === "rage" || state.phase === "moonlight",
    updateState: ({ event, state, world }) =>
      event.markerId === "005D"
        ? { ...state, stack: { id: event.targetId, name: event.target } }
        : { ...state, spread: state.spread || world.player.matches(event.targetId) },
  },
  {
    id: "stack-spread",
    eventKind: "headMarker",
    match: { markerId: markers },
    condition: ({ state }) => state.phase === "rage" || state.phase === "moonlight",
    task: { cancelOn: { triggerId: ["phase", "phase-two", "circuit-end"] } },
    delayMs: 100,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const first = state.markerWave === 0;
      const behind = !first && state.phase === "rage";
      const next = { ...state, markerWave: state.markerWave + 1, spread: false, stack: null };
      if (state.spread) {
        const later = behind ? "spreadBehind" : "global.spread";
        return { state: next, alerts: [callout(first ? "spreadStack" : later, info)] };
      }
      if (state.stack === null) {
        return { state: next };
      }
      const you = world.player.matches(state.stack.id);
      let key = you ? "global.stackOnYou" : "global.stackOnPlayer";
      if (first) {
        key = you ? "selfSpread" : "stackSpread";
      } else if (behind) {
        key = you ? "selfBehind" : "stackBehind";
      }
      return {
        state: next,
        alerts: [callout(key, you ? info : { ...info, values: { player: state.stack.name } })],
      };
    },
  },
  {
    id: "moonlight-count",
    eventKind: "ActionEffect",
    match: { abilityId: shadows, source: moonlitShadow },
    updateState: ({ state, world }) => ({
      ...state,
      shadowCount: nextMoonlightCount(state.shadowCount, world.combatStart() !== undefined),
    }),
  },
  {
    id: "moonlight-quadrants",
    eventKind: "ActionEffect",
    match: { abilityId: shadows, source: moonlitShadow },
    condition: ({ state }) => state.shadowCount !== null && state.shadowCount <= 4,
    delayMs: 100,
    task: { cancelOn: cancelPhaseWork },
    capture: ({ state, world, event }) => ({
      slot: state.shadowCount,
      actor: world.actor(event.sourceId).reference,
    }),
    guard: ({ capture, world, event }) =>
      world.actor(event.sourceId).matchesReference(capture.actor),
    request: ({ event, world }) => moonlightPositionRequest(world, event.sourceId),
    postRun: ({ event, state, capture, world, query }) => {
      if (capture.slot === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const right = event.abilityId === "A3E0";
      const dir = moonlightCleave(world, event.sourceId, query, right);
      if (dir === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const cleaves = { ...state.cleaves, [String(capture.slot)]: dir };
      const next = { ...state, cleaves };
      const first = moonlightQuadrant(cleaves, 1);
      const second = moonlightQuadrant(cleaves, 2);
      if (first !== undefined && second !== undefined) {
        return {
          state: next,
          alerts: [callout("quadrants", { ...info, durationMs: 10000, values: { first, second } })],
        };
      }
      return first !== undefined && capture.slot <= 2
        ? {
            state: next,
            alerts: [callout("direction", { ...info, durationMs: 10000, values: { dir: first } })],
          }
        : { state: next };
    },
  } satisfies EncounterTrigger<State, { slot: number | null; actor: ActorReference | null }>,
  {
    id: "moonlight-dash",
    eventKind: "StartsUsing",
    match: { abilityId: dashes, source: moonlitShadow },
    updateState: ({ state, world }) => ({
      ...state,
      dash: nextMoonlightCount(state.dash, world.combatStart() !== undefined),
    }),
  },
  {
    id: "moonlight-second",
    eventKind: "StartsUsing",
    match: { abilityId: dashes, source: moonlitShadow },
    condition: ({ state }) => state.dash === 2,
    task: { cancelOn: cancelPhaseWork },
    delayMs: ({ event }) => event.castTimeMs,
    postRun: ({ state }) => {
      const dir = moonlightQuadrant(state.cleaves, 2);
      return dir === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout("direction", { ...info, values: { dir } })] };
    },
  },
  {
    id: "moonlight-cardinals",
    eventKind: "StartsUsing",
    match: { abilityId: dashes, source: moonlitShadow },
    condition: ({ state }) => state.dash === 4,
    task: { cancelOn: cancelPhaseWork },
    delayMs: ({ event }) => event.castTimeMs + 1000,
    alert: callout("cardinals"),
  },
] satisfies EncounterTriggers<State>;

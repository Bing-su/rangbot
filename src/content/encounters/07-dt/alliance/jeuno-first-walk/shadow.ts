import type { EncounterTriggers } from "$src/content/authoring";
import { callout, isYou, responses } from "$src/content/global/responses";

import type { State } from "./state";

export const shadowTriggers = [
  {
    id: "shadow-lord-giga-slash",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: ["9F3E", "9F3F"] },
    postRun: ({ event }) => {
      const messageKey = {
        "9F3E": "shadow-lord-giga-slash.rightThenLeft",
        "9F3F": "shadow-lord-giga-slash.leftThenRight",
      }[event.abilityId];
      if (messageKey === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return { alerts: [callout(messageKey, { durationMs: 10000 })] };
    },
  },
  {
    id: "lordly-shadow-giga-slash",
    eventKind: "StartsUsing",
    match: { source: "Lordly Shadow", abilityId: ["9F3E", "9F3F"] },
    postRun: ({ event }) => {
      const messageKey = {
        "9F3E": "lordly-shadow-giga-slash.rightThenLeftShadow",
        "9F3F": "lordly-shadow-giga-slash.leftThenRightShadow",
      }[event.abilityId];
      if (messageKey === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return { alerts: [callout(messageKey, { durationMs: 10000 })] };
    },
  },
  {
    id: "shadow-lord-umbra-smash",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F5B" },
    alert: callout("shadow-lord-umbra-smash.avoidRadiatingLines", {
      severity: "info",
      durationMs: 5000,
    }),
  },
  {
    id: "shadow-lord-flames-of-hatred",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F69" },
    response: responses.aoe({ durationMs: 3000 }),
  },
  {
    id: "shadow-lord-cthonic-fury",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: ["9F4A", "9F4B"] },
    response: responses.aoe({ durationMs: 6000 }),
  },
  {
    id: "shadow-lord-burning-battlements",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F4F" },
    updateState: ({ state }) => ({ ...state, burningBattlements: true }),
  },
  {
    id: "shadow-lord-burning-keep",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F4E" },
    updateState: ({ state }) => ({ ...state, burningKeep: true }),
  },
  {
    id: "shadow-lord-burning-moat",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F4D" },
    suppressMs: 1000,
    delayMs: 200,
    postRun: ({ state }) => {
      let key = "shadow-lord-burning-moat.getInCircles";
      if (state.burningBattlements) {
        key = "shadow-lord-burning-moat.moatWithBattlements";
      } else if (state.burningKeep) {
        key = "shadow-lord-burning-moat.moatWithKeep";
      }
      return {
        alerts: [callout(key, { severity: "info", durationMs: 6000 })],
        state: { ...state, burningBattlements: false, burningKeep: false },
      };
    },
  },
  {
    id: "shadow-lord-burning-court",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F4C" },
    suppressMs: 1000,
    delayMs: 200,
    postRun: ({ state }) => {
      let key = "shadow-lord-burning-court.outOfCircles";
      if (state.burningBattlements) {
        key = "shadow-lord-burning-court.courtWithBattlements";
      } else if (state.burningKeep) {
        key = "shadow-lord-burning-court.courtWithKeep";
      }
      return {
        alerts: [callout(key, { severity: "info", durationMs: 6000 })],
        state: { ...state, burningBattlements: false, burningKeep: false },
      };
    },
  },
  {
    id: "shadow-lord-implosion",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: ["9F44", "9F45"] },
    postRun: ({ event }) => {
      const messageKey = {
        "9F44": "shadow-lord-implosion.rightAndOut",
        "9F45": "shadow-lord-implosion.leftAndOut",
      }[event.abilityId];
      if (messageKey === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return { alerts: [callout(messageKey, { durationMs: 7000 })] };
    },
  },
  {
    id: "lordly-shadow-implosion",
    eventKind: "StartsUsing",
    match: { source: "Lordly Shadow", abilityId: ["9F44", "9F45"] },
    delayMs: 3000,
    postRun: ({ event }) => {
      const messageKey = {
        "9F44": "lordly-shadow-implosion.rightAndOut",
        "9F45": "lordly-shadow-implosion.leftAndOut",
      }[event.abilityId];
      if (messageKey === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return { alerts: [callout(messageKey, { durationMs: 7000 })] };
    },
  },
  {
    id: "shadow-lord-nebula-progress",
    eventKind: "ActionEffect",
    // Both knockback actions and these later milestones follow the first Nebula cast.
    match: { source: "Shadow Lord", abilityId: ["A23C", "9F51", "A0B9", "A177"] },
    updateState: ({ state }) =>
      state.pastFirstNebula ? state : { ...state, pastFirstNebula: true },
  },
  {
    id: "shadow-lord-dark-nebula",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F50" },
    postRun: ({ state }) => ({
      alerts: [
        state.pastFirstNebula
          ? callout("shadow-lord-dark-nebula.lineMultiKnockback", {
              severity: "alert",
              durationMs: 3000,
            })
          : callout("shadow-lord-dark-nebula.lineSingleKnockback", {
              severity: "alert",
              durationMs: 3000,
            }),
      ],
      state: { ...state, pastFirstNebula: true },
    }),
  },
  {
    id: "shadow-lord-echoes-of-agony",
    eventKind: "headMarker",
    match: { markerId: "0221" },
    response: responses.stack({ durationMs: 3000 }),
  },
  {
    id: "shadow-lord-tera-slash",
    eventKind: "SystemLogMessage",
    match: { id: "29AB" },
    response: responses.bigAoe({ durationMs: 10000, severity: "alarm" }),
  },
  {
    id: "shadow-lord-unbridled-rage-collect",
    eventKind: "headMarker",
    match: { markerId: "01D7" },
    updateState: ({ state, event }) => ({
      ...state,
      rageTargets: [...state.rageTargets, event.targetId],
    }),
  },
  {
    id: "shadow-lord-unbridled-rage-call",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F67" },
    delayMs: 500,
    postRun: ({ state, world }) => ({
      alerts: [
        state.rageTargets.some((id) => world.player.matches(id))
          ? callout("global.tankCleaveOnYou", {
              severity: "alert",
              durationMs: 3000,
            })
          : callout("shadow-lord-unbridled-rage-call.avoidCleave", {
              severity: "alert",
              durationMs: 3000,
            }),
      ],
      state: { ...state, rageTargets: [] },
    }),
  },
  {
    id: "shadow-lord-dark-nova",
    eventKind: "headMarker",
    match: { markerId: "0137" },
    condition: isYou,
    response: responses.spread({ durationMs: 3000 }),
  },
  {
    id: "shadow-lord-binding-sigil",
    eventKind: "StartsUsing",
    match: { abilityId: "9F55" },
    alert: callout("shadow-lord-binding-sigil.sigilDodge", { severity: "info", durationMs: 10000 }),
  },
  {
    id: "shadow-lord-damning-strikes",
    eventKind: "StartsUsing",
    match: { abilityId: "9F57" },
    alert: callout("global.getTowers", { severity: "info", durationMs: 7000 }),
  },
  {
    id: "shadow-lord-nightfall-slash",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: ["A424", "A425", "A426", "A427"] },
    postRun: ({ event }) => {
      const messageKey = {
        A424: "shadow-lord-nightfall-slash.rightLeftBack",
        A425: "shadow-lord-nightfall-slash.rightLeftFront",
        A426: "shadow-lord-nightfall-slash.leftRightBack",
        A427: "shadow-lord-nightfall-slash.leftRightFront",
      }[event.abilityId];
      if (messageKey === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return { alerts: [callout(messageKey, { durationMs: 10000 })] };
    },
  },
  {
    id: "lordly-shadow-umbra-smash",
    eventKind: "StartsUsing",
    match: { abilityId: "9F53" },
    suppressMs: 1000,
    alert: callout("lordly-shadow-umbra-smash.smashDodge", { severity: "info", durationMs: 3000 }),
  },
  {
    id: "shadow-lord-doom-arc",
    eventKind: "StartsUsing",
    match: { source: "Shadow Lord", abilityId: "9F66" },
    alert: callout("common.bleedAoe", { severity: "info", durationMs: 14000 }),
  },
] satisfies EncounterTriggers<State>;

import type { EncounterTriggers } from "$src/content/authoring";
import { callout, responses } from "$src/content/global/responses";

import type { State } from "./state";

export const angelsTriggers = [
  {
    id: "angels-decisive-battle",
    eventKind: "Tether",
    match: { id: "012B" },
    condition: ({ event, world }) =>
      world.player.matches(event.sourceId) || world.player.matches(event.targetId),
    postRun: ({ event }) => {
      let angel: string | null = null;
      if (event.sourceId.startsWith("4")) {
        angel = event.source;
      } else if (event.targetId.startsWith("4")) {
        angel = event.target;
      }
      if (angel === null) {
        return {
          alerts: [
            callout("angels-decisive-battle.unknownAngel", { severity: "alert", durationMs: 3000 }),
          ],
        };
      }
      return {
        alerts: [
          callout("angels-decisive-battle.attackAngel", {
            severity: "alert",
            durationMs: 3000,
            values: { angel },
          }),
        ],
      };
    },
  },
  {
    id: "angels-cloudsplitter-collect",
    eventKind: "headMarker",
    match: { markerId: "01D0" },
    updateState: ({ state, event }) => ({
      ...state,
      splitterTargets: [...state.splitterTargets, event.targetId],
    }),
  },
  {
    id: "angels-cloudsplitter-call",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel MR", abilityId: "A076" },
    suppressMs: 1000,
    delayMs: 500,
    postRun: ({ state, world }) => ({
      alerts: [
        state.splitterTargets.some((id) => world.player.matches(id))
          ? callout("angels-cloudsplitter-call.cleaveOnYou", {
              severity: "alert",
              durationMs: 3000,
            })
          : callout("angels-cloudsplitter-call.avoidCleave", {
              severity: "alert",
              durationMs: 3000,
            }),
      ],
      state: { ...state, splitterTargets: [] },
    }),
  },
  {
    id: "angels-gekko",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel GK", abilityId: "A07A" },
    condition: ({ world, event }) => !world.player.matches(event.sourceId),
    postRun: ({ event }) => {
      return {
        alerts: [
          callout("common.lookAwayFromTarget", {
            severity: "alert",
            durationMs: event.castTimeMs,
            values: { name: event.source },
          }),
        ],
      };
    },
  },
  {
    id: "angels-meteor",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel TT", abilityId: "A08A" },
    condition: ({ world }) => world.player.hasCapability("silence"),
    alert: callout("common.interruptTarget", { severity: "alarm", durationMs: 5000 }),
    resolve: ({ event }) => ({ name: event.source }),
  },
  {
    id: "spiral-finish",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel MR", abilityId: "A06C" },
    delayMs: 5500,
    response: responses.knockback({ durationMs: 3000 }),
  },
  {
    id: "angels-havoc-spiral-clockwise",
    eventKind: "headMarker",
    match: { markerId: "00A7" },
    alert: callout("angels-havoc-spiral-clockwise.clockwise", {
      severity: "info",
      durationMs: 5000,
    }),
  },
  {
    id: "angels-havoc-spiral-counterclockwise",
    eventKind: "headMarker",
    match: { markerId: "00A8" },
    alert: callout("angels-havoc-spiral-counterclockwise.counterclockwise", {
      severity: "info",
      durationMs: 5000,
    }),
  },
  {
    id: "angels-dragonfall",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel GK", abilityId: "A07E" },
    alert: callout("angels-dragonfall.stacks", { severity: "alert", durationMs: 3000 }),
  },
  {
    id: "angels-arrogance-incarnate",
    eventKind: "headMarker",
    match: { markerId: "0131" },
    response: responses.stack({ durationMs: 3000 }),
  },
  {
    id: "angels-guillotine",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel TT", abilityId: "A067" },
    response: responses.getBehind({ durationMs: 10000 }),
  },
  {
    id: "angels-dominion-slash",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel EV", abilityId: "A085" },
    response: responses.aoe({ durationMs: 3000 }),
  },
  {
    id: "angels-holy",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel EV", abilityId: "A089" },
    response: responses.aoe({ durationMs: 3000 }),
  },
  {
    id: "angels-proud-palisade",
    eventKind: "AddedCombatant",
    match: { npcBaseId: "18260" },
    alert: callout("angels-proud-palisade.killShield", { severity: "alert", durationMs: 3000 }),
  },
  {
    id: "angels-mijin-gakure",
    eventKind: "LosesEffect",
    match: { effectId: "1140" },
    condition: ({ world }) => world.player.hasCapability("silence"),
    alert: callout("angels-mijin-gakure.interruptHM", { severity: "alarm", durationMs: 3000 }),
  },
  {
    id: "angels-chasing-tether",
    eventKind: "Tether",
    match: { id: "0125" },
    condition: ({ event, world }) =>
      world.player.matches(event.sourceId) || world.player.matches(event.targetId),
    alert: callout("angels-chasing-tether.runFromTether", { severity: "alert", durationMs: 10000 }),
  },
  {
    id: "angels-critical-reaver",
    eventKind: "StartsUsing",
    match: { source: "Ark Angel HM", abilityId: "A13B" },
    condition: ({ world }) => world.player.hasCapability("silence"),
    alert: callout("common.interruptTarget", { severity: "alarm", durationMs: 5000 }),
    resolve: ({ event }) => ({ name: event.source }),
  },
] satisfies EncounterTriggers<State>;

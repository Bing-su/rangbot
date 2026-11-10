import {
  type EncounterDefinition,
  callout,
  directionMessageKey,
  isYou,
  responses,
} from "$src/content/api";

import { doorbossTriggers } from "./doorboss-triggers";
import { solveEntrance, towerAssignment } from "./entrance";
import { fleshTriggers } from "./flesh";
import { idyllicTriggers } from "./idyllic";
import { manaTriggers } from "./mana";
import { meteorTriggers } from "./meteor";
import { replicationOneTriggers } from "./replication-one";
import { replicationTriggers } from "./replication-triggers";
import { r12sSettings } from "./settings";
import { slaughtershedTriggers } from "./slaughtershed";
import { sobatTriggers } from "./sobat";
import { type State, initialState } from "./state";

// shortcut: source mappings have synthetic coverage; finish the branch matrix and actual ACT validation before claiming complete R12S support.
export const encounter = {
  id: "dt-raid-r12s",
  zoneId: "52F",
  settings: r12sSettings,
  initialState,
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    ...doorbossTriggers,
    ...slaughtershedTriggers,
    ...sobatTriggers,
    ...fleshTriggers,
    ...replicationOneTriggers,
    ...manaTriggers,
    ...meteorTriggers,
    ...idyllicTriggers,
    ...replicationTriggers,
    {
      id: "phase-tracker",
      eventKind: "StartsUsing",
      match: { abilityId: ["BEC0", "B4C6", "B509"], source: "Lindwurm" },
      suppressMs: 1000,
      updateState: ({ event, state }) => {
        switch (event.abilityId) {
          case "BEC0":
            return { ...state, phase: "curtainCall" };
          case "B4C6":
            return { ...state, phase: "slaughtershed" };
          case "B509":
            return { ...state, phase: "idyllic" };
          default:
            return state;
        }
      },
    },
    {
      id: "the-fixer",
      eventKind: "StartsUsing",
      match: { abilityId: "B4D7", source: "Lindwurm" },
      response: responses.bigAoe({ severity: "alert", durationMs: 4700 }),
    },
    {
      id: "splattershed",
      eventKind: "StartsUsing",
      match: { abilityId: ["B9C3", "B9C4"], source: "Lindwurm" },
      response: responses.aoe(),
    },
    {
      id: "mitotic-phase",
      eventGroup: "entrance",
      events: {
        GainsEffect: {
          match: { effectId: "DE6" },
          condition: (context) =>
            isYou(context) && !["40C", "40D", "40E", "40F"].includes(context.event.count),
          instance: () => "assignment",
          postRun: ({ event, state }) => {
            const assignment = towerAssignment(event.count);
            return {
              state: { ...state, towerAssignment: assignment },
              ...(assignment === null
                ? { diagnostic: "insufficientEvidence" }
                : {
                    alerts: [
                      callout(`${assignment}Tower`, { severity: "info", durationMs: 10000 }),
                    ],
                  }),
            };
          },
        },
        StartsUsing: {
          match: { abilityId: ["B4A1", "B4A2"] },
          instance: () => "pattern",
          suppressMs: 5000,
          postRun: ({ event, state }) => {
            const pattern = event.abilityId === "B4A1" ? "cardinal" : "intercardinal";
            const direction = solveEntrance(state.towerAssignment, pattern);
            return direction === undefined
              ? { diagnostic: "insufficientEvidence" }
              : { alerts: [callout(directionMessageKey(direction), { severity: "info" })] };
          },
        },
      },
    },
    {
      id: "rotting-flesh",
      eventKind: "GainsEffect",
      match: { effectId: "129B" },
      condition: isYou,
      // Receipt state is shared with Ravenous Reach; both source handlers describe the same observation.
      updateState: ({ state }) => ({ ...state, hasRot: true }),
      alert: callout("rottingFlesh", { severity: "info", durationMs: 10000 }),
    },
    {
      id: "ravenous-reach-2",
      eventKind: "ActionEffect",
      match: { abilityId: ["B49A", "B49B"], source: "Lindwurm" },
      condition: ({ state }) => state.phase === "curtainCall",

      postRun: ({ event, state }) => {
        if (event.abilityId === "B49A") {
          return { alerts: [callout(state.hasRot ? "getHitEast" : "safeWest")] };
        }
        return { alerts: [callout(state.hasRot ? "getHitWest" : "safeEast")] };
      },
    },
    {
      id: "curtain-call-spreads",
      eventKind: "StartsUsing",
      match: { abilityId: "BEC0", source: "Lindwurm" },
      alert: callout("baitPuddles", { severity: "info" }),
    },
    {
      id: "slaughtershed",
      eventKind: "StartsUsing",
      match: { abilityId: ["B4C6", "B4C3"], source: "Lindwurm" },
      response: responses.bigAoe({ severity: "alert" }),
    },
    {
      id: "refreshing-overkill",
      eventKind: "ActionEffect",
      match: { abilityId: "B539", source: "Lindwurm" },
      suppressMs: 9999000,
      response: responses.bigAoe({ severity: "alert", durationMs: 5000 }),
    },
    {
      id: "arcadia-aflame",
      eventKind: "StartsUsing",
      match: { abilityId: "B528", source: "Lindwurm" },
      response: responses.bigAoe({ severity: "alert" }),
    },
    {
      id: "mutation",
      eventKind: "GainsEffect",
      match: { effectId: ["12A1", "12A3"] },
      condition: isYou,
      updateState: ({ event, state }) => ({
        ...state,
        mutation: event.effectId === "12A1" ? "alpha" : "beta",
      }),

      postRun: ({ event }) => ({
        alerts: [
          {
            ...callout(event.effectId === "12A1" ? "mutationAlpha" : "mutationBeta", {
              severity: "info",
            }),
            speechKey: event.effectId === "12A1" ? "mutationAlphaSpeech" : "mutationBetaSpeech",
          },
        ],
      }),
    },
    {
      id: "idyllic-dream",
      eventKind: "StartsUsing",
      match: { abilityId: "B509", source: "Lindwurm" },
      response: responses.bigAoe({ severity: "alert", durationMs: 4700 }),
    },
    {
      id: "arcadian-arcanum",
      eventKind: "StartsUsing",
      match: { abilityId: "B529", source: "Lindwurm" },
      response: responses.spread(),
    },
    {
      id: "hot-blooded",
      eventKind: "GainsEffect",
      match: { effectId: "12A0" },
      condition: isYou,

      postRun: ({ event }) => ({
        alerts: [callout("global.stopMoving", { severity: "alarm", durationMs: event.durationMs })],
      }),
    },
    {
      id: "arcadian-hell-1",
      eventKind: "StartsUsing",
      match: { abilityId: "B533", source: "Lindwurm" },
      suppressMs: 9999000,
      response: responses.aoe({ durationMs: 4700 }),
    },
    {
      id: "arcadian-hell-2",
      eventKind: "StartsUsing",
      match: { abilityId: "B535", source: "Lindschrat" },
      suppressMs: 9999000,
      response: responses.bigAoe({ durationMs: 4700 }),
    },
  ],
} satisfies EncounterDefinition<
  State,
  {
    entrance: "GainsEffect" | "StartsUsing";
    replicationLifecycle: "StartsUsing" | "AddedCombatant";
    mortalSlayer: "AddedCombatant" | "ActionEffect";
    curtainChains: "GainsEffect" | "LosesEffect";
    splitScourge: "ActorControl" | "ActionEffect";
    manaSpheres: "AddedCombatant" | "AbilityExtra" | "RemovedCombatant";
  }
>;

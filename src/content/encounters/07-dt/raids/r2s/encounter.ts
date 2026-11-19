import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

import { hearts } from "./hearts";
import { type State, initialState } from "./state";
import { venom } from "./venom";

export const encounter = defineEncounter({
  id: "dt-raid-r2s",
  zoneId: "4CC",
  initialState,
  triggers: [
    ...hearts,
    ...venom,
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["9183", "9C24", "9C25", "9C26", "918F"], source: "Honey B. Lovely" },
      response: responses.aoe(),
    },
    {
      id: "store-partners",
      eventKind: "StartsUsing",
      match: { abilityId: ["9185", "9B09"], source: "Honey B. Lovely" },
      updateState: ({ state }) => ({ ...state, stored: "partners" }),
      alert: callout("stored.partners", { severity: "info" }),
    },
    {
      id: "store-spread",
      eventKind: "StartsUsing",
      match: { abilityId: ["9184", "9B08"], source: "Honey B. Lovely" },
      updateState: ({ state }) => ({ ...state, stored: "spread" }),
      alert: callout("stored.spread", { severity: "info" }),
    },
    {
      id: "beeline",
      eventKind: "StartsUsing",
      match: { abilityId: ["9186", "9B0C"], source: "Honey B. Lovely" },
      alert: callout("global.sides"),
    },
    {
      id: "beeline-reminder",
      eventKind: "StartsUsing",
      match: { abilityId: ["9186", "9B0C"], source: "Honey B. Lovely" },
      delayMs: 1500,
      postRun: ({ state }) => ({
        alerts: [callout(`reminder.middle.${state.stored ?? "none"}`, { severity: "info" })],
      }),
    },
    {
      id: "beeline-resolve",
      eventKind: "ActionEffect",
      match: { abilityId: ["9186", "9B0C"], source: "Honey B. Lovely" },
      postRun: ({ state }) => ({ alerts: [callout(`resolve.middle.${state.stored ?? "none"}`)] }),
    },
    {
      id: "twist",
      eventKind: "StartsUsing",
      match: { abilityId: ["9187", "9B0D"], source: "Honey B. Lovely" },
      alert: callout("getUnder"),
    },
    {
      id: "twist-reminder",
      eventKind: "StartsUsing",
      match: { abilityId: ["9187", "9B0D"], source: "Honey B. Lovely" },
      delayMs: 1500,
      postRun: ({ state }) => ({
        alerts: [callout(`reminder.out.${state.stored ?? "none"}`, { severity: "info" })],
      }),
    },
    {
      id: "twist-resolve",
      eventKind: "ActionEffect",
      match: { abilityId: ["9187", "9B0D"], source: "Honey B. Lovely" },
      postRun: ({ state }) => ({ alerts: [callout(`resolve.out.${state.stored ?? "none"}`)] }),
    },
    {
      id: "loveseeker",
      eventKind: "StartsUsing",
      match: { abilityId: "9B7D", source: "Honey B. Lovely" },
      alert: callout("global.getOut"),
    },
    {
      id: "centerstage",
      eventKind: "StartsUsing",
      match: { abilityId: "91AC", source: "Honey B. Lovely" },
      alert: callout("centerstage", { severity: "info", durationMs: 9000 }),
    },
    {
      id: "outerstage",
      eventKind: "StartsUsing",
      match: { abilityId: "91AD", source: "Honey B. Lovely" },
      alert: callout("outerstage", { severity: "info", durationMs: 9000 }),
    },
    {
      id: "rotten-heart",
      eventKind: "StartsUsing",
      match: { abilityId: "91AA", source: "Honey B. Lovely" },
      response: responses.bigAoe(),
    },
  ],
} satisfies EncounterDefinition<State>);

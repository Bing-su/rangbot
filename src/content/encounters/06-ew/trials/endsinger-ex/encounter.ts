import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { type State, boss, headTriggers } from "./heads";
import { starTriggers } from "./stars";

const elenchosCombos = ["Tower", "", "Groups", "", "", "Tower", "Groups", ""] as const;
const echoTypes = [
  { effectId: "BB0", message: "global.stackOnYou" },
  { effectId: "BAD", message: "donut" },
  { effectId: "BAF", message: "flare" },
  { effectId: "BAE", message: "global.spread" },
] as const;
const rewind = new Map([
  ["17C", 2],
  ["17D", 1],
  ["17E", 0],
]);
const echoTriggers = echoTypes.map(
  ({ effectId, message }) =>
    ({
      id: `echo-${effectId}`,
      eventKind: "GainsEffect",
      match: { effectId },
      condition: isYou,
      suppressMs: 60000,
      postRun: ({ state }) => ({
        state: { ...state, echoed: [...state.echoed, message] },
        alerts: [callout(message, { severity: "info" })],
      }),
    }) satisfies EncounterTrigger<State>,
);

export const encounter = defineEncounter({
  id: "ew-trial-endsinger-ex",
  zoneId: "3E6",
  initialState: (): State => ({
    elenchosCount: 0,
    diairesisId: null,
    headPhase: null,
    heads: {},
    rewindHeads: {},
    echoed: [],
  }),
  triggers: [
    {
      id: "elegeia",
      eventKind: "ActionEffect",
      match: { abilityId: "6FF6", source: boss },
      suppressMs: 1000,
      response: responses.aoe(),
    },
    onCast("telos", { abilityId: "702E", source: boss }, responses.bigAoe()),
    {
      id: "telomania",
      eventKind: "ActionEffect",
      match: { abilityId: "72C3", source: boss },
      suppressMs: 1000,
      alert: callout("global.bleedAoe", { severity: "info" }),
    },
    {
      id: "elenchos",
      eventKind: "StartsUsing",
      match: { abilityId: ["7020", "7022"], source: boss },
      postRun: ({ state, event }) => {
        const combo = elenchosCombos[state.elenchosCount] ?? "";
        const location = event.abilityId === "7022" ? "sides" : "middle";
        return {
          state: { ...state, elenchosCount: state.elenchosCount + 1 },
          alerts: [callout(location + combo, { durationMs: 5000 })],
        };
      },
    },
    onCast(
      "hubris",
      { abilityId: "702C", source: boss },
      responses.tankCleave({ severity: "alert" }),
    ),
    onCast(
      "grip-of-despair",
      { abilityId: "701D", source: boss },
      callout("stackMiddle", { severity: "info" }),
    ),
    {
      id: "grip-of-despair-chains",
      eventKind: "GainsEffect",
      match: { effectId: "BB1" },
      condition: isYou,
      alert: callout("breakChains"),
    },
    {
      id: "eironeia",
      eventKind: "StartsUsing",
      match: { abilityId: ["702F", "7030"], source: boss },
      suppressMs: 4000,
      condition: ({ state }) => elenchosCombos[state.elenchosCount - 1] !== "Groups",
      alert: callout("global.healerGroups", { severity: "info" }),
    },
    ...starTriggers,
    ...headTriggers,
    ...echoTriggers,
    {
      id: "echo-rewind",
      eventKind: "GainsEffect",
      match: { effectId: "95D" },
      condition: isYou,
      postRun: ({ state, event }) => {
        const index = rewind.get(event.count);
        const message = index === undefined ? undefined : state.echoed[index];
        return message === undefined
          ? { diagnostic: "insufficientEvidence" }
          : { alerts: [callout(message, { severity: "info" })] };
      },
    },
  ],
} satisfies EncounterDefinition<State>);

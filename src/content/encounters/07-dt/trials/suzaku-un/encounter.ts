import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

export const encounter = defineEncounter({
  id: "dt-trial-suzaku-un",
  zoneId: "4F8",
  triggers: [
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["A7FC", "A807"], source: "Suzaku" },
      response: responses.aoe(),
    },
    {
      id: "rekindle",
      eventKind: "headMarker",
      match: { markerId: "008B" },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "cremate",
      eventKind: "StartsUsing",
      match: { abilityId: "A7FB", source: "Suzaku" },
      response: responses.tankBuster(),
    },
    {
      id: "phantom-flurry-buster",
      eventKind: "StartsUsing",
      match: { abilityId: "A804", source: "Suzaku" },
      alert: callout("global.tankBuster"),
    },
    {
      id: "phantom-flurry-behind",
      eventKind: "ActionEffect",
      match: { abilityId: "A804", source: "Suzaku" },
      response: responses.getBehind(),
    },
    {
      id: "scathing-net",
      eventKind: "headMarker",
      match: { markerId: "00A1" },
      response: responses.stack(),
    },
    {
      id: "mesmerizing-melody",
      eventKind: "StartsUsing",
      match: { abilityId: "A802", source: "Suzaku" },
      alert: callout("global.getOut"),
    },
    {
      id: "ruthless-refrain",
      eventKind: "StartsUsing",
      match: { abilityId: "A803", source: "Suzaku" },
      alert: callout("global.getIn"),
    },
  ],
} satisfies EncounterDefinition);

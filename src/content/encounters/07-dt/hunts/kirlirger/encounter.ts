import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

const boss = "Kirlirger the Abhorrent";

export const encounter = defineEncounter({
  id: "dt-hunt-kirlirger",
  zoneId: "4A3",
  triggers: [
    {
      id: "out",
      eventKind: "StartsUsing",
      match: { abilityId: ["9A28", "9A23", "9A3C"], source: boss },
      alert: callout("global.getOut"),
    },
    {
      id: "under",
      eventKind: "StartsUsing",
      match: { abilityId: ["9A29", "9BC3", "9A27"], source: boss },
      alert: callout("global.getUnder"),
    },
    {
      id: "behind",
      eventKind: "StartsUsing",
      match: { abilityId: ["9A2A", "9A31", "9A72"], source: boss },
      response: responses.getBehind(),
    },
    {
      id: "front",
      eventKind: "StartsUsing",
      match: { abilityId: ["9A2B", "9BC5", "9A35"], source: boss },
      alert: callout("global.goFront"),
    },
    {
      id: "enervating-gloom",
      eventKind: "StartsUsing",
      match: { abilityId: "9A38", source: boss },
      response: responses.stack({ severity: "info" }),
    },
    {
      id: "flying-fist",
      eventKind: "StartsUsing",
      match: { abilityId: "9A64", source: boss },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "odious-uproar",
      eventKind: "StartsUsing",
      match: { abilityId: "9A39", source: boss },
      response: responses.aoe(),
    },
  ],
} satisfies EncounterDefinition);

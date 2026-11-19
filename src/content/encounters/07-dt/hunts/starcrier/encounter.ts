import { type EncounterDefinition, callout, defineEncounter } from "$src/content/api";

const boss = "Starcrier";

export const encounter = defineEncounter({
  id: "dt-hunt-starcrier",
  zoneId: "4A5",
  triggers: [
    {
      id: "wingsbreadth",
      eventKind: "StartsUsing",
      match: { abilityId: "90AE", source: boss },
      alert: callout("global.outOfMelee"),
    },
    {
      id: "stormwall",
      eventKind: "StartsUsing",
      match: { abilityId: "90AF", source: boss },
      alert: callout("global.getIn"),
    },
    {
      id: "aero",
      eventKind: "StartsUsing",
      match: { abilityId: "912B", source: boss },
      alert: callout("global.aoe", { severity: "info" }),
    },
    {
      id: "swiftwind",
      eventKind: "StartsUsing",
      match: { abilityId: "91B9", source: boss },
      alert: callout("global.awayFromFront"),
    },
  ],
} satisfies EncounterDefinition);

import { type EncounterDefinition, defineEncounter } from "$src/content/api";

export const encounter = defineEncounter({
  id: "dt-trial-zelenia",
  zoneId: "4F6",
} satisfies EncounterDefinition);

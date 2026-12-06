import { type EncounterDefinition, callout, defineEncounter, onCast } from "$src/content/api";

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-11-20",
  zoneId: "44C",
  triggers: [
    onCast(
      "mean-thrash",
      { abilityId: "7E93", source: "Orthos Sawtooth" },
      callout("global.goFront"),
    ),
  ],
} satisfies EncounterDefinition);

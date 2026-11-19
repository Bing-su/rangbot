import { type EncounterDefinition, callout, defineEncounter } from "$src/content/api";

const boss = "Cat's Eye";

export const encounter = defineEncounter({
  id: "dt-hunt-cats-eye",
  zoneId: "4A8",
  triggers: [
    {
      id: "gravitational-wave",
      eventKind: "StartsUsing",
      match: { abilityId: "9BCF", source: boss },
      alert: callout("global.aoe", { severity: "info" }),
    },
    {
      id: "jump-away",
      eventKind: "StartsUsing",
      match: { abilityId: "966E", source: boss },
      alert: callout("faceAwayLanding", { durationMs: 7500 }),
    },
    {
      id: "jump-toward",
      eventKind: "StartsUsing",
      match: { abilityId: "966F", source: boss },
      alert: callout("faceTowardLanding", { durationMs: 7500 }),
    },
    {
      id: "stack-away",
      eventKind: "StartsUsing",
      match: { abilityId: "9673", source: boss },
      alert: callout("stackAway"),
    },
    {
      id: "stack-toward",
      eventKind: "StartsUsing",
      match: { abilityId: "9AF4", source: boss },
      alert: callout("stackToward"),
    },
  ],
} satisfies EncounterDefinition);

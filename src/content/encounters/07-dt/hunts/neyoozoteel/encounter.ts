import { type EncounterDefinition, callout, defineEncounter } from "$src/content/api";

const boss = "Neyoozoteel";

export const encounter = defineEncounter({
  id: "dt-hunt-neyoozoteel",
  zoneId: "4A5",
  triggers: [
    {
      id: "noxious-sap",
      eventKind: "StartsUsing",
      match: { abilityId: "91BC", source: boss },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "cocopult",
      eventKind: "StartsUsing",
      match: { abilityId: "91BB", source: boss },
      alert: callout("stackThenAway", { severity: "info" }),
    },
    {
      id: "omen-front",
      eventKind: "ActionEffect",
      match: { abilityId: "9200", source: boss },
      alert: callout("global.goFront", { durationMs: 19000 }),
    },
    {
      id: "omen-right",
      eventKind: "ActionEffect",
      match: { abilityId: "9201", source: boss },
      alert: callout("global.goRight", { durationMs: 19000 }),
    },
    {
      id: "omen-left",
      eventKind: "ActionEffect",
      match: { abilityId: "9202", source: boss },
      alert: callout("global.goLeft", { durationMs: 19000 }),
    },
    {
      id: "omen-behind",
      eventKind: "ActionEffect",
      match: { abilityId: "9203", source: boss },
      alert: callout("global.getBehind", { durationMs: 19000 }),
    },
  ],
} satisfies EncounterDefinition);

import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-01-10",
  zoneId: "44B",
  triggers: [
    {
      id: "big-burst",
      eventKind: "StartsUsing",
      match: { abilityId: "7E7D", source: "Orthos Grenade" },
      alert: callout("global.getOut"),
    },
    {
      id: "wild-horn",
      eventKind: "StartsUsing",
      match: { abilityId: "7E7C", source: "Orthos Behemoth" },
      condition: isYou,
      response: responses.knockback(),
    },
    {
      id: "dread-gaze",
      eventKind: "StartsUsing",
      match: { abilityId: "7E82", source: "Orthos Fachan" },
      alert: callout("global.awayFromFront"),
    },
    onCast("mandrastorm", { abilityId: "7AF7", source: "Gancanagh" }, responses.aoe()),
  ],
} satisfies EncounterDefinition);

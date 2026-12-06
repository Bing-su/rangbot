import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const tiamat = "Tiamat's Clone";

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-21-30",
  zoneId: "44D",
  triggers: [
    onCast(
      "swinge",
      { abilityId: "7EA5", source: "Lesser Orthos Dragon" },
      callout("global.awayFromFront"),
    ),
    onCast(
      "electromagnetism",
      { abilityId: "7E9D", source: "Orthoknight" },
      callout("global.getOut"),
    ),
    onCast("scythe-tail", { abilityId: "7EAC", source: "Orthos Vanara" }, callout("global.getOut")),
    onCast(
      "diamondback",
      { abilityId: "7EAF", source: "Orthoshelled Dragon" },
      responses.interrupt(),
    ),
    onCast(
      "cold-gaze",
      { abilityId: "7EAB", source: "Orthos Brobinyak" },
      callout("global.awayFromFront"),
    ),
    onCast("dark-wyrmwing", { abilityId: "7C65", source: tiamat }, callout("getMiddle")),
    onCast("dark-wyrmtail", { abilityId: "7C63", source: tiamat }, callout("global.sides")),
    {
      id: "whei-morn",
      eventKind: "headMarker",
      match: { markerId: "00C5" },
      condition: isYou,
      alert: callout("chasingPuddles"),
    },
  ],
} satisfies EncounterDefinition);

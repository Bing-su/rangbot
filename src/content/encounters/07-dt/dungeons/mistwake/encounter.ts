import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

const catoblepas = "Treno Catoblepas";
const amdusias = "Amdusias";
const griffin = "Thundergust Griffin";

export const encounter = defineEncounter({
  id: "dt-dungeon-mistwake",
  zoneId: "522",
  triggers: [
    {
      id: "earthquake",
      eventKind: "StartsUsing",
      match: { abilityId: "A93F", source: catoblepas },
      response: responses.aoe(),
    },
    {
      id: "thunder-ii",
      eventKind: "StartsUsing",
      match: { abilityId: "A943", source: catoblepas },
      alert: callout("spreadAwayFromRocks", { severity: "info" }),
    },
    {
      id: "bedeviling-light",
      eventKind: "StartsUsing",
      match: { abilityId: "A942", source: catoblepas },
      alert: callout("hideBehindRock"),
    },
    {
      id: "catoblepas-buster",
      eventKind: "StartsUsing",
      match: { abilityId: "A941", source: catoblepas },
      response: responses.tankBuster(),
    },
    {
      id: "ray-on-you",
      eventKind: "StartsUsing",
      match: { abilityId: "AF19", source: catoblepas },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      alert: callout("pointLaserAwayFromRocks"),
    },
    {
      id: "ray-stack",
      eventKind: "StartsUsing",
      match: { abilityId: "AF19", source: catoblepas },
      condition: ({ event, world }) => !world.player.matches(event.targetId),
      response: responses.stack(),
    },
    {
      id: "petribreath",
      eventKind: "StartsUsing",
      match: { abilityId: "A947", source: catoblepas },
      alert: callout("awayFromFront"),
    },
    {
      id: "concerto-behind",
      eventKind: "StartsUsing",
      match: { abilityId: "B118", source: amdusias },
      response: responses.getBehind(),
    },
    {
      id: "concerto-front",
      eventKind: "StartsUsing",
      match: { abilityId: "B11D", source: amdusias },
      alert: callout("goFront"),
    },
    {
      id: "amdusias-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["B126", "B120"], source: amdusias },
      response: responses.aoe(),
    },
    {
      id: "shockbolt",
      eventKind: "StartsUsing",
      match: { abilityId: "B12C", source: amdusias },
      response: responses.tankBuster(),
    },
    {
      id: "amdusias-thunder-iii",
      eventKind: "StartsUsing",
      match: { abilityId: "B129", source: amdusias },
      response: responses.stack(),
    },
    {
      id: "thunderspark",
      eventKind: "StartsUsing",
      match: { abilityId: "B0EB", source: griffin },
      response: responses.aoe(),
    },
    {
      id: "high-volts",
      eventKind: "StartsUsing",
      match: { abilityId: "B0EC", source: griffin },
      response: responses.spread(),
    },
    {
      id: "golden-talons",
      eventKind: "StartsUsing",
      match: { abilityId: "B0F9", source: griffin },
      response: responses.tankBuster(),
    },
  ],
} satisfies EncounterDefinition);

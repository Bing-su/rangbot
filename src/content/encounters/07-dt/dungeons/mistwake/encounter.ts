import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

const catoblepas = "Treno Catoblepas";
const amdusias = "Amdusias";
const griffin = "Thundergust Griffin";

export const encounter = defineEncounter({
  id: "dt-dungeon-mistwake",
  zoneId: "522",
  triggers: [
    onCast("earthquake", { abilityId: "A93F", source: catoblepas }, responses.aoe()),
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
    onCast("catoblepas-buster", { abilityId: "A941", source: catoblepas }, responses.tankBuster()),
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
    onCast("concerto-behind", { abilityId: "B118", source: amdusias }, responses.getBehind()),
    {
      id: "concerto-front",
      eventKind: "StartsUsing",
      match: { abilityId: "B11D", source: amdusias },
      alert: callout("goFront"),
    },
    onCast("amdusias-raidwide", { abilityId: ["B126", "B120"], source: amdusias }, responses.aoe()),
    onCast("shockbolt", { abilityId: "B12C", source: amdusias }, responses.tankBuster()),
    onCast("amdusias-thunder-iii", { abilityId: "B129", source: amdusias }, responses.stack()),
    onCast("thunderspark", { abilityId: "B0EB", source: griffin }, responses.aoe()),
    onCast("high-volts", { abilityId: "B0EC", source: griffin }, responses.spread()),
    onCast("golden-talons", { abilityId: "B0F9", source: griffin }, responses.tankBuster()),
  ],
} satisfies EncounterDefinition);

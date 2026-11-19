import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const zaghnal = "Lindblum Zaghnal";
const kanilokka = "Overseer Kanilokka";
const lunipyati = "Lunipyati";

export const encounter = defineEncounter({
  id: "dt-dungeon-yuweyawata",
  zoneId: "4DA",
  triggers: [
    {
      id: "zaghnal-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["9EBB", "9EB7", "A133"], source: zaghnal },
      response: responses.aoe(),
    },
    {
      id: "caber-toss",
      eventKind: "StartsUsing",
      match: { abilityId: "9EB0", source: zaghnal },
      delayMs: ({ event }) => Math.max(0, event.castTimeMs - 5000),
      alert: callout("awayFromPillar", { severity: "info", durationMs: 5000 }),
    },
    {
      id: "lightning-storm",
      eventKind: "StartsUsing",
      match: { abilityId: "9EBD", source: zaghnal },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "raw-electrope",
      eventKind: "AddedCombatant",
      match: { npcNameId: "13622" },
      suppressMs: 1000,
      alert: callout("killAdds", { severity: "info" }),
    },
    {
      id: "sparking-fissure-big",
      eventKind: "StartsUsing",
      match: { abilityId: "A12A", source: zaghnal },
      delayMs: ({ event }) => Math.max(0, event.castTimeMs - 5000),
      response: responses.bigAoe({ severity: "alert", durationMs: 5000 }),
    },
    {
      id: "dark-souls",
      eventKind: "StartsUsing",
      match: { abilityId: "9ED2", source: kanilokka },
      response: responses.tankBuster(),
    },
    {
      id: "kanilokka-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["9EC0", "9EC7"], source: kanilokka },
      response: responses.aoe(),
    },
    {
      id: "phantom-flood",
      eventKind: "StartsUsing",
      match: { abilityId: "9EC4", source: kanilokka },
      alert: callout("global.getIn"),
    },
    {
      id: "telltale-tears",
      eventKind: "StartsUsing",
      match: { abilityId: "9EC9", source: kanilokka },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "lost-hope",
      eventKind: "ActionEffect",
      match: { abilityId: "9EC5", source: kanilokka },
      suppressMs: 1000,
      alert: callout("global.getOut", { durationMs: 17000 }),
    },
    {
      id: "necrohazard",
      eventKind: "StartsUsing",
      match: { abilityId: "9EC6", source: kanilokka },
      delayMs: ({ event }) => Math.max(0, event.castTimeMs - 4000),
      response: responses.bigAoe(),
    },
    {
      id: "soul-douse",
      eventKind: "StartsUsing",
      match: { abilityId: "9ECB", source: kanilokka },
      response: responses.stack(),
    },
    {
      id: "raging-claw",
      eventKind: "StartsUsing",
      match: { abilityId: "9EA4", source: lunipyati },
      response: responses.getBehind(),
    },
    {
      id: "lunipyati-raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["9E9B", "9EAA"], source: lunipyati },
      response: responses.aoe(),
    },
    {
      id: "jagged-edge",
      eventKind: "StartsUsing",
      match: { abilityId: "9EA7", source: lunipyati },
      condition: isYou,
      response: responses.spread(),
    },
    {
      id: "crater-carve",
      eventKind: "StartsUsing",
      match: { abilityId: "9E9D", source: lunipyati },
      delayMs: ({ event }) => Math.max(0, event.castTimeMs - 4000),
      alert: callout("global.getOut"),
    },
    {
      id: "beastly-roar",
      eventKind: "StartsUsing",
      match: { abilityId: "9EA2", source: lunipyati },
      alert: callout("awayFromBoss"),
    },
    {
      id: "turali-stone-iv",
      eventKind: "StartsUsing",
      match: { abilityId: "9EA8", source: lunipyati },
      response: responses.stack(),
    },
    {
      id: "slabber",
      eventKind: "StartsUsing",
      match: { abilityId: "9EAB", source: lunipyati },
      response: responses.tankBuster(),
    },
  ],
} satisfies EncounterDefinition);

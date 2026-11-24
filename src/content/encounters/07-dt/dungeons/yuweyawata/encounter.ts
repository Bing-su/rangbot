import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const zaghnal = "Lindblum Zaghnal";
const kanilokka = "Overseer Kanilokka";
const lunipyati = "Lunipyati";

export const encounter = defineEncounter({
  id: "dt-dungeon-yuweyawata",
  zoneId: "4DA",
  triggers: [
    onCast(
      "zaghnal-raidwide",
      { abilityId: ["9EBB", "9EB7", "A133"], source: zaghnal },
      responses.aoe(),
    ),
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
    onCast("dark-souls", { abilityId: "9ED2", source: kanilokka }, responses.tankBuster()),
    onCast(
      "kanilokka-raidwide",
      { abilityId: ["9EC0", "9EC7"], source: kanilokka },
      responses.aoe(),
    ),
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
    onCast("soul-douse", { abilityId: "9ECB", source: kanilokka }, responses.stack()),
    onCast("raging-claw", { abilityId: "9EA4", source: lunipyati }, responses.getBehind()),
    onCast(
      "lunipyati-raidwide",
      { abilityId: ["9E9B", "9EAA"], source: lunipyati },
      responses.aoe(),
    ),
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
    onCast("turali-stone-iv", { abilityId: "9EA8", source: lunipyati }, responses.stack()),
    onCast("slabber", { abilityId: "9EAB", source: lunipyati }, responses.tankBuster()),
  ],
} satisfies EncounterDefinition);

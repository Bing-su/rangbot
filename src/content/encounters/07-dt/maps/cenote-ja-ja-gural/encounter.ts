import {
  type EncounterDefinition,
  type EncounterTrigger,
  callout,
  defineEncounter,
  responses,
} from "$src/content/api";

const fortuneSpawns = [
  { id: "alpaca-of-fortune", npcNameId: "13240" },
  { id: "uolon-of-fortune", npcNameId: "13241" },
].map(({ id, npcNameId }): EncounterTrigger => ({
  id,
  eventKind: "AddedCombatant",
  scope: "territory",
  match: { npcNameId },
  suppressMs: 1000,
  postRun: ({ event }) => ({
    alerts: [callout("fortuneSpawn", { severity: "info", values: { name: event.name } })],
  }),
}));

export const encounter = defineEncounter({
  id: "dt-map-cenote-ja-ja-gural",
  zoneId: "4B9",
  triggers: [
    ...fortuneSpawns,
    {
      id: "tuligora-troupes",
      eventKind: "AddedCombatant",
      scope: "territory",
      match: { npcNameId: ["13242", "13243", "13244", "13245", "13246"] },
      suppressMs: 1000,
      alert: callout("troupesSpawn", { severity: "info" }),
    },
    {
      id: "pyreburst",
      eventKind: "StartsUsing",
      match: { abilityId: "9576", source: "Bull Apollyon" },
      response: responses.aoe(),
    },
    {
      id: "blade",
      eventKind: "StartsUsing",
      match: { abilityId: "9575", source: "Bull Apollyon" },
      response: responses.tankBuster(),
    },
    {
      id: "golden-gall",
      eventKind: "StartsUsing",
      match: { abilityId: "957B", source: "Golden Molter" },
      response: responses.getBehind(),
    },
    {
      id: "blinding-light",
      eventKind: "StartsUsing",
      match: { abilityId: "96B4", source: "Golden Molter" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      response: responses.spread(),
    },
    {
      id: "lightburst",
      eventKind: "StartsUsing",
      match: { abilityId: "9583", source: "Golden Molter" },
      response: responses.aoe(),
    },
    {
      id: "lap",
      eventKind: "StartsUsing",
      match: { abilityId: "9582", source: "Golden Molter" },
      response: responses.tankBuster(),
    },
  ],
} satisfies EncounterDefinition);

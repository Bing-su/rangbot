import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const boss = "Ogbunabali";
const info = { severity: "info" } as const;

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-41-50",
  zoneId: "505",
  triggers: [
    {
      id: "smite-of-rage",
      eventKind: "StartsUsing",
      match: { abilityId: "AEAA", source: "Traverse Weapon" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "whirl-of-rage",
      eventKind: "StartsUsing",
      match: { abilityId: "AEAB", source: "Traverse Weapon" },
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "tortoise-stomp",
      eventKind: "StartsUsing",
      match: { abilityId: "A2FC", source: "Traverse Tolba" },
      delayMs: beforeCastEnds(3000),
      alert: callout("global.outOfMelee", info),
    },
    {
      id: "creeping-combination",
      eventKind: "StartsUsing",
      match: { abilityId: "A37E", source: "Traverse Triffid" },
      alert: callout("global.sides"),
    },
    {
      id: "magnetic-shock",
      eventKind: "StartsUsing",
      match: { abilityId: "A1D3", source: "Traverse Petreffigy" },
      alert: callout("drawIn", info),
    },
    {
      id: "plaincracker",
      eventKind: "StartsUsing",
      match: { abilityId: "A228", source: "Traverse Petreffigy" },
      delayMs: beforeCastEnds(3000),
      alert: callout("global.getOut"),
    },
    {
      id: "dripping-fang",
      eventKind: "StartsUsing",
      match: { abilityId: "A37A", source: "Traverse Anaconda" },
      response: responses.stunOrInterrupt(),
    },
    {
      id: "tail-smash",
      eventKind: "StartsUsing",
      match: { abilityId: "AEA7", source: "Traverse Pincerbeak" },
      alert: callout("global.getOut"),
    },
    {
      id: "liquefaction",
      eventKind: "StartsUsing",
      match: { abilityId: "AA0B", source: boss },
      alert: callout("standOnRock"),
    },
    {
      id: "sandpit",
      eventKind: "headMarker",
      match: { markerId: "0280" },
      condition: isYou,
      alert: callout("chasingSandpit"),
    },
    {
      id: "biting-wind",
      eventKind: "StartsUsing",
      match: { abilityId: "AA12", source: boss },
      delayMs: beforeCastEnds(3000),
      alert: callout("standInQuicksand", { countdownMs: 3000 }),
    },
  ],
} satisfies EncounterDefinition);

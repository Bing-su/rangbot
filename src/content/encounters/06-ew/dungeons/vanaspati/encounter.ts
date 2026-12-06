import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const snatcher = "Terminus Snatcher";
const wrecker = "Terminus Wrecker";
const svarbhanu = "Svarbhanu";

export const encounter = defineEncounter({
  id: "ew-dungeon-vanaspati",
  zoneId: "3CA",
  triggers: [
    onCast("note-of-despair", { abilityId: "6238", source: snatcher }, responses.aoe()),
    onCast(
      "mouth-off",
      { abilityId: "6231", source: snatcher },
      callout("silentMouth", { severity: "info" }),
    ),
    onCast("last-gasp", { abilityId: "6235", source: snatcher }, responses.tankBuster()),
    onCast("what-is-right", { abilityId: "6233", source: snatcher }, responses.goLeft()),
    onCast("what-is-left", { abilityId: "6234", source: snatcher }, responses.goRight()),
    {
      id: "wallow",
      eventKind: "StartsUsing",
      match: { abilityId: "6236", source: snatcher },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("meaningless-destruction", { abilityId: "6241", source: wrecker }, responses.aoe()),
    onCast("total-wreck", { abilityId: "6242", source: wrecker }, responses.tankBuster()),
    {
      id: "aether-spray-knockback",
      eventKind: "StartsUsing",
      match: { abilityId: "623C", source: wrecker },
      delayMs: beforeCastEnds(5000),
      response: responses.knockback(),
    },
    onCast(
      "aether-spray-bubble",
      { abilityId: "623B", source: wrecker },
      callout("getInBubble", { severity: "info" }),
    ),
    onCast(
      "double-hex-eye",
      { abilityId: "6C21", source: "Terminus Twitcher" },
      callout("global.lookAway", { severity: "info" }),
    ),
    onCast("flames-of-decay", { abilityId: "6252", source: svarbhanu }, responses.aoe()),
    {
      id: "cosmic-kiss-spread",
      eventKind: "StartsUsing",
      match: { abilityId: "6250", source: svarbhanu },
      condition: isYou,
      response: responses.spread(),
    },
    onCast("gnashing-of-teeth", { abilityId: "6253", source: svarbhanu }, responses.tankBuster()),
    onCast(
      "aetherial-disruption",
      { abilityId: "6248", source: svarbhanu },
      callout("oppositeColor", { severity: "info" }),
    ),
  ],
} satisfies EncounterDefinition);

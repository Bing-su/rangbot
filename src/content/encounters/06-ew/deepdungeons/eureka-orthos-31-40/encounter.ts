import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const twintania = "Twintania's Clone";

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-31-40",
  zoneId: "44E",
  resetOn: [
    { combatTransition: "changed" },
    { eventKind: "ActorControl", match: { command: ["4000000F", "40000010"] } },
  ],
  triggers: [
    onCast(
      "double-hex-eye",
      { abilityId: "7EB5", source: "Orthos Mirrorknight" },
      callout("global.lookAway"),
    ),
    onCast(
      "particle-collision",
      { abilityId: "7F25", source: "Orthospider" },
      callout("global.outOfMelee"),
    ),
    onCast(
      "cursed-gaze",
      { abilityId: "7EC0", source: "Orthonaga" },
      callout("global.awayFromFront"),
    ),
    onCast("111-tonze-swing", { abilityId: "7EB8", source: "Orthotaur" }, callout("global.getOut")),
    onCast(
      "11-tonze-swipe",
      { abilityId: "7EB7", source: "Orthotaur" },
      callout("global.awayFromFront"),
    ),
    onCast("forearming", { abilityId: "8193", source: "Phantom Orthoray" }, responses.getBehind()),
    onCast(
      "atmospheric-displacement",
      { abilityId: "7EB4", source: "Phantom Orthoray" },
      callout("global.getOut"),
    ),
    onCast("rams-voice", { abilityId: "7EBB", source: "Orthochimera" }, callout("global.getOut")),
    onCast(
      "dragons-voice",
      { abilityId: "7EBC", source: "Orthochimera" },
      callout("global.getUnder"),
    ),
    {
      id: "kneeling-snath",
      eventKind: "StartsUsing",
      match: { abilityId: "7EC1", source: "Orthoempuse" },
      condition: isYou,
      response: responses.knockback(),
    },
    {
      id: "twister",
      eventKind: "StartsUsing",
      match: { abilityId: "7AEC", source: twintania },
      delayMs: beforeCastEnds(1000),
      alert: callout("twisters"),
    },
    onCast("twisting-dive", { abilityId: "7AEF", source: twintania }, callout("divebomb")),
    {
      id: "twisting-dive-twisters",
      eventKind: "ActionEffect",
      match: { abilityId: "7AEF", source: twintania },
      alert: callout("twisters"),
    },
    onCast("turbine", { abilityId: "7AEB", source: twintania }, responses.knockback()),
  ],
} satisfies EncounterDefinition);

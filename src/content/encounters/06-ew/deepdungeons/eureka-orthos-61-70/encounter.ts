import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const gowrow = "Orthos Gowrow";
const drake = "Orthos Drake";
const boss = "Aeturna";

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-61-70",
  zoneId: "451",
  triggers: [
    onCast("whip-back", { abilityId: "80BA", source: "Orthos Cobra" }, callout("global.goFront")),
    onCast("body-press", { abilityId: "80CF", source: "Orthos Palleon" }, callout("global.getOut")),
    onCast("ripper-claw", { abilityId: "80D7", source: gowrow }, responses.getBehind()),
    onCast("tail-smash", { abilityId: "80DA", source: gowrow }, callout("global.goFront")),
    onCast("smoldering-scales", { abilityId: "80B8", source: drake }, responses.stun()),
    {
      id: "blaze-spikes",
      eventKind: "GainsEffect",
      match: { effectId: "C5", target: drake },
      alert: callout("stopAttackingTarget"),
      resolve: ({ event }) => ({ target: event.target }),
    },
    onCast(
      "electric-cachexia",
      { abilityId: "80D3", source: "Orthos Falak" },
      callout("global.getIn"),
    ),
    onCast(
      "stone-gaze",
      { abilityId: "80C7", source: "Orthos Basilisk" },
      callout("global.awayFromFront"),
    ),
    onCast("steel-claw", { abilityId: "7AD5", source: boss }, responses.tankBuster()),
    {
      id: "ferocity",
      eventKind: "Tether",
      match: { id: "0039", source: boss },
      condition: isYou,
      alert: callout("awayFromBoss"),
    },
    onCast(
      "preternatural-turn-in",
      { abilityId: "7ACD", source: boss },
      callout("global.getUnder"),
    ),
    onCast("preternatural-turn-out", { abilityId: "7ACC", source: boss }, callout("global.getOut")),
    onCast("roar", { abilityId: "7ACB", source: boss }, responses.aoe()),
  ],
} satisfies EncounterDefinition);

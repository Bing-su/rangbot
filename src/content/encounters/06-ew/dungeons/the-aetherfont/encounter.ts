import { callout, defineEncounter, isYou, onCast, responses } from "$src/content/api";

const lyngbakr = "Lyngbakr";
const arkas = "Arkas";
const octomammoth = "Octomammoth";

export const encounter = defineEncounter({
  id: "ew-dungeon-the-aetherfont",
  zoneId: "466",
  triggers: [
    onCast("lyngbakr-raidwide", { abilityId: ["823A", "8237"], source: lyngbakr }, responses.aoe()),
    onCast("lyngbakr-tidal-breath", { abilityId: "8240", source: lyngbakr }, responses.getBehind()),
    onCast(
      "floodstide",
      { abilityId: "823D", source: lyngbakr },
      responses.spread({ durationMs: 8000 }),
    ),
    onCast("tidalspout", { abilityId: "823F", source: lyngbakr }, responses.stack()),
    onCast("sonic-bloop", { abilityId: "8241", source: lyngbakr }, responses.tankBuster()),
    onCast("initial-battle-cry", { abilityId: "872D", source: arkas }, responses.aoe()),
    onCast("battle-cry", { abilityId: "8254", source: arkas }, callout("aoeGetMiddle")),
    onCast("ripper-claw", { abilityId: "8258", source: arkas }, responses.tankBuster()),
    onCast("lightning-claw", { abilityId: "8798", source: arkas }, responses.stack()),
    {
      // The stack's damage is followed by a centered AoE.
      id: "electrify",
      eventKind: "ActionEffect",
      match: { abilityId: "8256", source: arkas },
      suppressMs: 5000,
      alert: callout("global.getOut"),
    },
    onCast("tidal-roar", { abilityId: "824C", source: octomammoth }, responses.aoe()),
    onCast("saline-spit", { abilityId: "8248", source: octomammoth }, callout("betweenPlatforms")),
    {
      id: "water-drop",
      eventKind: "StartsUsing",
      match: { abilityId: "8684", source: octomammoth },
      condition: isYou,
      response: responses.spread(),
    },
    onCast(
      "octomammoth-tidal-breath",
      { abilityId: "824A", source: octomammoth },
      responses.getBehind(),
    ),
    onCast(
      "breathstroke",
      { abilityId: "86F7", source: octomammoth },
      callout("behindAvoidTentacles"),
    ),
  ],
});

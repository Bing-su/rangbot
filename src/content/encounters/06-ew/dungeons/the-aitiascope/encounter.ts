import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

const livia = "Livia the Undeterred";
const rhitahtyn = "Rhitahtyn the Unshakable";
const amon = "Amon the Undying";

export const encounter = defineEncounter({
  id: "ew-dungeon-the-aitiascope",
  zoneId: "3D2",
  triggers: [
    onCast("frustration", { abilityId: "6448", source: livia }, responses.aoe()),
    onCast(
      "aglaea-climb-ne-sw",
      { abilityId: "6442", source: livia },
      callout("backRightFrontLeft"),
    ),
    onCast(
      "aglaea-climb-nw-se",
      { abilityId: "6443", source: livia },
      callout("backLeftFrontRight"),
    ),
    onCast(
      "aglaea-bite",
      { abilityId: "6449", source: livia },
      responses.tankCleave({ severity: "alert" }),
    ),
    onCast("ignis-odi", { abilityId: "644D", source: livia }, responses.stack()),
    onCast("tartarean-impact", { abilityId: "6455", source: rhitahtyn }, responses.aoe()),
    onCast(
      "shield-skewer",
      { abilityId: "6450", source: rhitahtyn },
      callout("brokenCrystal", { severity: "info" }),
    ),
    onCast(
      "shrapnel-shell",
      { abilityId: "6452", source: rhitahtyn },
      callout("crosshairs", { severity: "info" }),
    ),
    onCast("anvil-of-tartarus", { abilityId: "6456", source: rhitahtyn }, responses.tankBuster()),
    onCast("lost-opportunity", { abilityId: "6B1F", source: "Sinking Regret" }, responses.stun()),
    onCast("dark-forte", { abilityId: "6464", source: amon }, responses.tankBuster()),
    {
      id: "dreams-of-ice",
      eventKind: "ActionEffect",
      match: { abilityId: "6C6C", source: "Ysayle's Spirit" },
      suppressMs: 1000,
      alert: callout("hideBehindIce"),
    },
    onCast("entracte", { abilityId: "6465", source: amon }, responses.aoe()),
    onCast("right-firaga-forte", { abilityId: "6460", source: amon }, responses.goRight()),
    onCast("left-firaga-forte", { abilityId: "6461", source: amon }, responses.goLeft()),
  ],
} satisfies EncounterDefinition);

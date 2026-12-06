import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const chimera = "Servomechanical Chimera 14X";
const outThenIn = callout("outThenIn", { speechKey: "global.outThenInSpeech" });
const inThenOut = callout("inThenOut", { speechKey: "global.inThenOutSpeech" });

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-41-50",
  zoneId: "44F",
  resetOn: [
    { combatTransition: "changed" },
    { eventKind: "ActorControl", match: { command: ["4000000F", "40000010"] } },
  ],
  triggers: [
    onCast(
      "elbow-drop",
      { abilityId: "8198", source: "Orthos Bergthurs" },
      callout("global.goFront"),
    ),
    onCast("quake", { abilityId: "7ED6", source: "Orthos Acheron" }, responses.interruptOrOut()),
    onCast(
      "bloody-puddle",
      { abilityId: "7ECC", source: "Orthos Kelpie" },
      callout("global.getOut"),
    ),
    onCast("sickly-sneeze", { abilityId: "7ED9", source: "Orthos Goobbue" }, responses.getBehind()),
    onCast("explosion", { abilityId: "7EC4", source: "Orthos Gelato" }, callout("global.getOut")),
    onCast(
      "abyssal-cry",
      { abilityId: "7ED3", source: "Orthos Hoarhound" },
      responses.breakLineOfSight(),
    ),
    onCast("leftbreathed-thunder", { abilityId: "7C75", source: chimera }, responses.goRight()),
    onCast("rightbreathed-cold", { abilityId: "7C77", source: chimera }, responses.goLeft()),
    onCast("songs-ice-thunder", { abilityId: "7C6B", source: chimera }, outThenIn),
    onCast("songs-thunder-ice", { abilityId: "7C6C", source: chimera }, inThenOut),
    {
      id: "chimera-tether",
      eventKind: "Tether",
      match: { id: "0039", source: chimera },
      condition: isYou,
      alert: callout("awayFromBoss"),
    },
    {
      id: "cold-thunder",
      eventKind: "StartsUsing",
      match: { abilityId: "7C6F", source: chimera },
      delayMs: 2000,
      alert: outThenIn,
    },
    {
      id: "thunderous-cold",
      eventKind: "StartsUsing",
      match: { abilityId: "7C70", source: chimera },
      delayMs: 2000,
      alert: inThenOut,
    },
    {
      id: "cacophony-tether",
      eventKind: "Tether",
      match: { id: "0011", source: "Cacophony" },
      condition: isYou,
      alert: callout("orbOnYou", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition);

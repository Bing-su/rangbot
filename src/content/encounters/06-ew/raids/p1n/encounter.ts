import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  onCast,
  responses,
  shouldWarnForPhysicalTankBuster,
} from "$src/content/api";

const source = "Erichthonios";

export const encounter = defineEncounter({
  id: "ew-raid-p1n",
  zoneId: "3EA",
  triggers: [
    onCast("flail-right", { abilityId: "6DA2", source }, responses.goLeft()),
    onCast("flail-left", { abilityId: "6DA3", source }, responses.goRight()),
    onCast("raidwide", { abilityId: ["65F4", "65E9", "65EA"], source }, responses.aoe()),
    {
      id: "pitiless-flail-knockback",
      eventKind: "headMarker",
      match: { markerId: "0001" },
      condition: isYou,
      response: responses.knockback(),
    },
    {
      id: "pitiless-flail-stack",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      alert: callout("global.stackMarker"),
    },
    {
      id: "intemperance",
      eventKind: "GainsEffect",
      match: { effectId: ["AB3", "AB4"] },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [callout(event.effectId === "AB3" ? "intemperanceRed" : "intemperanceBlue")],
      }),
    },
    {
      id: "heavy-hand",
      eventKind: "StartsUsing",
      match: { abilityId: "65F3", source },
      condition: shouldWarnForPhysicalTankBuster,
      response: responses.tankBuster(),
    },
    {
      id: "aetherchain",
      eventKind: "GainsEffect",
      match: { effectId: "893" },
      postRun: ({ event }) => ({
        alerts: [callout(event.count === "14C" ? "standOnLight" : "standOnFire")],
      }),
    },
  ],
} satisfies EncounterDefinition);

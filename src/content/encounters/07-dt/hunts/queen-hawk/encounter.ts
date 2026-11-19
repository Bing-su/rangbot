import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const boss = "Queen Hawk";
const marchDirections: Readonly<Record<string, string>> = {
  "871": "forward",
  "872": "backward",
  "873": "left",
  "874": "right",
};

export const encounter = defineEncounter({
  id: "dt-hunt-queen-hawk",
  zoneId: "4A3",
  triggers: [
    {
      id: "bee-be-gone",
      eventKind: "StartsUsing",
      match: { abilityId: "9A3A", source: boss },
      alert: callout("stayOut", { durationMs: 13000 }),
    },
    {
      id: "bee-be-here",
      eventKind: "StartsUsing",
      match: { abilityId: "9A3B", source: boss },
      alert: callout("stayIn", { durationMs: 13000 }),
    },
    {
      id: "resonant-buzz",
      eventKind: "StartsUsing",
      match: { abilityId: "9A3E", source: boss },
      response: responses.aoe(),
    },
    {
      id: "forced-march",
      eventKind: "GainsEffect",
      match: { effectId: ["871", "872", "873", "874"], source: boss },
      condition: isYou,
      postRun: ({ event }) => {
        const direction = marchDirections[event.effectId];
        return direction === undefined
          ? {}
          : { alerts: [callout(`march.${direction}`, { severity: "info", durationMs: 8000 })] };
      },
    },
    {
      id: "straight-spindle",
      eventKind: "StartsUsing",
      match: { abilityId: "9A42", source: boss },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "frenzied-sting",
      eventKind: "StartsUsing",
      match: { abilityId: "9A41", source: boss },
      response: responses.tankBuster(),
    },
  ],
} satisfies EncounterDefinition);

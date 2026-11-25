import {
  type EncounterDefinition,
  callout,
  canInterrupt,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const boss = "Keheniheyamewi";
const marchDirections = new Map<string, string>([
  ["871", "forward"],
  ["872", "backward"],
  ["873", "left"],
  ["874", "right"],
]);
const marchMatch = { effectId: ["871", "872", "873", "874"], source: boss } as const;

function marchWarning(key: string, effectId: string) {
  const direction = marchDirections.get(effectId);
  return direction === undefined
    ? {}
    : { alerts: [callout(key, { severity: "info", values: { direction } })] };
}

export const encounter = defineEncounter({
  id: "dt-hunt-keheniheyamewi",
  zoneId: "4A6",
  triggers: [
    {
      id: "scatterscourge",
      eventKind: "StartsUsing",
      match: { abilityId: "9B7F", source: boss },
      alert: callout("global.getIn"),
    },
    {
      id: "body-press",
      eventKind: "StartsUsing",
      match: { abilityId: ["9C7F", "96FB"], source: boss },
      alert: callout("global.outOfMelee"),
    },
    {
      id: "slippery-scatterscourge",
      eventKind: "StartsUsing",
      match: { abilityId: "96F8", source: boss },
      alert: callout("followDash", { severity: "info" }),
    },
    {
      id: "march-later",
      eventKind: "GainsEffect",
      match: marchMatch,
      condition: isYou,
      postRun: ({ event }) => marchWarning("marchLater", event.effectId),
    },
    {
      id: "march-soon",
      eventKind: "GainsEffect",
      match: marchMatch,
      condition: isYou,
      delayMs: ({ event }) => Math.max(0, event.durationMs - 4000),
      postRun: ({ event }) => marchWarning("march", event.effectId),
    },
    {
      id: "malignant-mucus",
      eventKind: "StartsUsing",
      match: { abilityId: "96FD", source: boss },
      condition: canInterrupt,
      response: responses.stunOrInterrupt(),
    },
  ],
} satisfies EncounterDefinition);

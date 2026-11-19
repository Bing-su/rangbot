import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  isYou,
} from "$src/content/api";

const boss = "Forgiven Treachery";
const grip = ["9E67", "AF7F"] as const;
const halo: Readonly<Partial<Record<string, string>>> = {
  "9ADA": "middleOrOuter",
  "9ADB": "innerOrOuter",
  "9AFA": "innerOrMiddle",
  "9B3F": "innerOrMiddle",
};

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-21-30",
  zoneId: "503",
  triggers: [
    {
      id: "parasitism",
      eventKind: "StartsUsing",
      match: { abilityId: "AE89", source: "Traverse Clionid" },
      postRun: (context) => {
        const target = context.event.target;
        if (isYou(context)) {
          return { alerts: [callout("parasitismOnYou")] };
        }
        return {
          alerts: [
            target === ""
              ? callout("parasitism")
              : callout("parasitismOnPlayer", { values: { player: target } }),
          ],
        };
      },
    },
    {
      id: "swinge",
      eventKind: "StartsUsing",
      match: { abilityId: "AE8C", source: "Forgiven Intolerance" },
      alert: callout("global.getOut"),
    },
    {
      id: "ripper-claw",
      eventKind: "StartsUsing",
      match: { abilityId: "AE7D", source: "Forgiven Ambition" },
      alert: callout("global.awayFromFront"),
    },
    {
      id: "brutal-halo",
      eventKind: "StartsUsing",
      match: { abilityId: ["9ADA", "9ADB", "9AFA", "9B3F"], source: boss },
      delayMs: beforeCastEnds(4000),
      postRun: ({ event }) => {
        const key = halo[event.abilityId];
        return {
          alerts:
            key === undefined
              ? []
              : [callout(key, { severity: "info", durationMs: 4000, countdownMs: 4000 })],
        };
      },
    },
    {
      id: "grip-of-salvation",
      eventKind: "StartsUsing",
      match: { abilityId: grip, source: boss },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "9E67" ? "global.goLeft" : "global.goRight", {
            durationMs: event.castTimeMs,
          }),
        ],
      }),
    },
    {
      id: "salvations-reach",
      eventKind: "ActionEffect",
      match: { abilityId: grip, source: boss },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "9E67" ? "rightBehindHand" : "leftBehindHand", {
            durationMs: 8000,
          }),
        ],
      }),
    },
    {
      id: "divine-favor",
      eventKind: "headMarker",
      match: { markerId: "00C5" },
      condition: isYou,
      alert: callout("chasingAoeOnYou", { durationMs: 12000 }),
    },
  ],
} satisfies EncounterDefinition);

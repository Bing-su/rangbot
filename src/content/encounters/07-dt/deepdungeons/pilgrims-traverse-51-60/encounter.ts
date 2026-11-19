import {
  type EncounterDefinition,
  beforeCastEnds,
  callout,
  defineEncounter,
  responses,
} from "$src/content/api";

const boss = "Ancestral Maliktender";
const bird = "Traverse Phorusrhacos";
const saichania = "Traverse Saichania";
const info = { severity: "info" } as const;

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-51-60",
  zoneId: "506",
  triggers: [
    {
      id: "painful-gust",
      eventKind: "StartsUsing",
      match: { abilityId: "AEB7", source: bird },
      alert: callout("global.getOut"),
    },
    {
      id: "pain-storm",
      eventKind: "StartsUsing",
      match: { abilityId: "AEB8", source: bird },
      response: responses.getBehind(),
    },
    {
      id: "whorl-of-hurt",
      eventKind: "StartsUsing",
      match: { abilityId: "AEB9", source: bird },
      alert: callout("global.getIn"),
    },
    {
      id: "smoldering-scales",
      eventKind: "StartsUsing",
      match: { abilityId: "A4E4", source: "Traverse Monitor" },
      delayMs: beforeCastEnds(1000),
      postRun: ({ event }) => ({
        alerts: [
          callout("stopAttackingTarget", {
            values: { target: event.target || event.source },
            durationMs: 7000,
            countdownMs: 7000,
          }),
        ],
      }),
    },
    {
      id: "earthen-auger",
      eventKind: "StartsUsing",
      match: { abilityId: "A46B", source: "Traverse Sand Serpent" },
      response: responses.getBehind(),
    },
    {
      id: "heavy-scrapline",
      eventKind: "StartsUsing",
      match: { abilityId: "AEC1", source: "Traverse Gigant" },
      alert: callout("global.getOut"),
    },
    {
      id: "bafflement-bulb",
      eventKind: "StartsUsing",
      match: { abilityId: "A4A0", source: saichania },
      response: responses.stunOrInterrupt(),
    },
    {
      id: "trounce",
      eventKind: "StartsUsing",
      match: { abilityId: "A4A3", source: saichania },
      response: responses.getBehind(),
    },
    {
      id: "mighty-spin",
      eventKind: "StartsUsing",
      match: { abilityId: "A4A4", source: saichania },
      alert: callout("global.getOut"),
    },
    {
      id: "scythe-tail",
      eventKind: "StartsUsing",
      match: { abilityId: "AEBB", source: "Traverse Howler" },
      alert: callout("global.getOut"),
    },
    {
      id: "master-of-levin",
      eventKind: "StartsUsing",
      match: { abilityId: "AEBC", source: "Traverse Howler" },
      alert: callout("global.getIn"),
    },
    {
      id: "spineshot",
      eventKind: "StartsUsing",
      match: { abilityId: "AF42", source: boss },
      alert: callout("global.sides"),
    },
    {
      id: "spinning-needles",
      eventKind: "StartsUsing",
      match: { abilityId: ["AF43", "AF44"], source: boss },
      postRun: ({ event }) => ({
        alerts: [
          callout(event.abilityId === "AF43" ? "rotateCounterclockwise" : "rotateClockwise", {
            durationMs: 16000,
          }),
        ],
      }),
    },
    {
      id: "stone-march",
      eventKind: "StartsUsing",
      match: { abilityId: ["AF3E", "AF3F"], source: boss },
      postRun: ({ event }) => ({
        alerts: [callout(event.abilityId === "AF3E" ? "marchOnce" : "marchTwice", info)],
      }),
    },
  ],
} satisfies EncounterDefinition);

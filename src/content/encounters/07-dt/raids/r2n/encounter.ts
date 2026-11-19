import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

export const encounter = defineEncounter({
  id: "dt-raid-r2n",
  zoneId: "4CB",
  triggers: [
    {
      id: "call-me-honey",
      eventKind: "StartsUsing",
      match: { abilityId: "9164", source: "Honey B. Lovely" },
      response: responses.aoe(),
    },
    {
      id: "honey-beeline",
      eventKind: "StartsUsing",
      match: { abilityId: ["9B39", "9B3B"], source: "Honey B. Lovely" },
      alert: callout("global.sides"),
    },
    {
      id: "tempting-twist",
      eventKind: "StartsUsing",
      match: { abilityId: ["9B3A", "9B3C"], source: "Honey B. Lovely" },
      alert: callout("getUnder", { severity: "info" }),
    },
    {
      id: "honeyed-breeze",
      eventKind: "StartsUsing",
      match: { abilityId: "9167", source: "Honey B. Lovely" },
      response: responses.tankBuster(),
    },
    {
      id: "drop-of-venom",
      eventKind: "StartsUsing",
      match: { abilityId: "9170", source: "Honey B. Lovely" },
      response: responses.stack(),
    },
    {
      id: "blow-kiss",
      eventKind: "StartsUsing",
      match: { abilityId: "9173", source: "Honey B. Lovely" },
      alert: callout("awayFromFront"),
    },
    {
      id: "heartsore",
      eventKind: "StartsUsing",
      match: { abilityId: "917A", source: "Honey B. Lovely" },
      suppressMs: 5000,
      response: responses.spread(),
    },
    {
      id: "loveseeker",
      eventKind: "StartsUsing",
      match: { abilityId: "9AC1", source: "Honey B. Lovely" },
      alert: callout("global.getOut"),
    },
    {
      id: "honey-b-finale",
      eventKind: "StartsUsing",
      match: { abilityId: "917B", source: "Honey B. Lovely" },
      response: responses.aoe(),
    },
    {
      id: "heartsick",
      eventKind: "StartsUsing",
      match: { abilityId: "9B8D", source: "Honey B. Lovely" },
      suppressMs: 1000,
      alert: callout("stacks", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition);

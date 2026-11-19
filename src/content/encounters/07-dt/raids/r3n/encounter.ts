import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

export const encounter = defineEncounter({
  id: "dt-raid-r3n",
  zoneId: "4CD",
  triggers: [
    {
      id: "brutal-burn",
      eventKind: "StartsUsing",
      match: { abilityId: "9429", source: "Brute Bomber" },
      response: responses.stack(),
    },
    {
      id: "brutal-impact",
      eventKind: "StartsUsing",
      match: { abilityId: "93D6", source: "Brute Bomber" },
      response: responses.aoe(),
    },
    {
      id: "knuckle-sandwich",
      eventKind: "StartsUsing",
      match: { abilityId: "93D5", source: "Brute Bomber" },
      response: responses.tankBuster(),
    },
    {
      id: "lariat-east",
      eventKind: "StartsUsing",
      match: { abilityId: "9AD4", source: "Brute Bomber" },
      alert: callout("east"),
    },
    {
      id: "lariat-west",
      eventKind: "StartsUsing",
      match: { abilityId: "9AD5", source: "Brute Bomber" },
      alert: callout("west"),
    },
    {
      id: "murderous-mist",
      eventKind: "StartsUsing",
      match: { abilityId: "93B5", source: "Brute Bomber" },
      response: responses.getBehind(),
    },
    {
      id: "barbarous-barrage",
      eventKind: "StartsUsing",
      match: { abilityId: "93B2", source: "Brute Bomber" },
      alert: callout("towers", { severity: "info" }),
    },
    {
      id: "clockwise",
      eventKind: "StartsUsing",
      match: { abilityId: ["93D0", "9B42"], source: "Brute Bomber" },
      alert: callout("clockwise", { severity: "info" }),
    },
    {
      id: "counterclockwise",
      eventKind: "StartsUsing",
      match: { abilityId: ["93D1", "9B43"], source: "Brute Bomber" },
      alert: callout("counterclockwise", { severity: "info" }),
    },
    {
      id: "fuses",
      eventKind: "StartsUsing",
      match: { abilityId: "93B6", source: "Brute Bomber" },
      alert: callout("fuses", { severity: "info" }),
    },
    {
      id: "lariat-east-west",
      eventKind: "StartsUsing",
      match: { abilityId: "9ADC", source: "Brute Bomber" },
      alert: callout("eastWest", { severity: "info", durationMs: 15000 }),
    },
    {
      id: "lariat-east-east",
      eventKind: "StartsUsing",
      match: { abilityId: "9ADD", source: "Brute Bomber" },
      alert: callout("eastEast", { severity: "info", durationMs: 15000 }),
    },
    {
      id: "lariat-west-east",
      eventKind: "StartsUsing",
      match: { abilityId: "9ADE", source: "Brute Bomber" },
      alert: callout("westEast", { severity: "info", durationMs: 15000 }),
    },
    {
      id: "lariat-west-west",
      eventKind: "StartsUsing",
      match: { abilityId: "9ADF", source: "Brute Bomber" },
      alert: callout("westWest", { severity: "info", durationMs: 15000 }),
    },
  ],
} satisfies EncounterDefinition);

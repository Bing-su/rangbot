import { beforeEffectExpires, defineEncounter } from "$src/content/api";
import type { EncounterDefinition } from "$src/content/authoring";
import { callout, isYou, responses } from "$src/content/global/responses";

// Reapplied effects retain the first accepted duration's suppression deadline.
export const encounter = defineEncounter({
  id: "dt-hunt-arch-aethereater",
  zoneId: ["4A3", "4A4", "4A5", "4A6", "4A7", "4A8"],
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["9A57", "9A58", "9B9F", "9BA0"], source: "Arch Aethereater" },
      response: responses.aoe(),
    },
    {
      id: "obliterate",
      eventKind: "StartsUsing",
      match: { abilityId: "9A5B", source: "Arch Aethereater" },
      response: responses.stack(),
    },
    {
      id: "meltdown",
      eventKind: "StartsUsing",
      match: { abilityId: "9A5C", source: "Arch Aethereater" },
      alert: callout("awayFromFront"),
    },
    {
      id: "heat",
      eventKind: "GainsEffect",
      match: { effectId: "102D" },
      condition: isYou,
      delayMs: beforeEffectExpires(3000),
      suppressMs: ({ event }) => event.durationMs,
      response: responses.stopMoving(),
    },
    {
      id: "cold",
      eventKind: "GainsEffect",
      match: { effectId: "102E" },
      condition: isYou,
      delayMs: beforeEffectExpires(3000),
      suppressMs: ({ event }) => event.durationMs,
      alert: callout("frozen", { severity: "info" }),
    },
    {
      id: "blizzard",
      eventKind: "StartsUsing",
      match: { abilityId: "9B96", source: "Arch Aethereater" },
      alert: callout("global.getUnder"),
    },
    {
      id: "fire",
      eventKind: "StartsUsing",
      match: { abilityId: "9B9D", source: "Arch Aethereater" },
      alert: callout("global.getOut"),
    },
    {
      id: "ice-left",
      eventKind: "StartsUsing",
      match: { abilityId: "9A53", source: "Arch Aethereater" },
      alert: callout("rightUnder", { durationMs: 7500 }),
    },
    {
      id: "ice-right",
      eventKind: "StartsUsing",
      match: { abilityId: "9A56", source: "Arch Aethereater" },
      alert: callout("leftUnder", { durationMs: 7500 }),
    },
    {
      id: "fire-right",
      eventKind: "StartsUsing",
      match: { abilityId: "9A54", source: "Arch Aethereater" },
      alert: callout("leftOut", { durationMs: 7500 }),
    },
    {
      id: "fire-left",
      eventKind: "StartsUsing",
      match: { abilityId: "9A55", source: "Arch Aethereater" },
      alert: callout("rightOut", { durationMs: 7500 }),
    },
  ],
} satisfies EncounterDefinition);

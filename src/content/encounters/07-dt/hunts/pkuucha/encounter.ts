import type { EncounterDefinition } from "$src/content/authoring";

// Observe the executed action, then schedule the source-derived 1.2-second follow-up.
export const encounter = {
  id: "dt-hunt-pkuucha",
  zoneId: "4A4",
  rootActor: (event) => (event.kind === "Ability" ? event.sourceId : undefined),
  triggers: [
    {
      id: "march-followup",
      eventKind: "Ability",
      match: { abilityId: "9B75" },
      delayMs: 1200,
      alert: { messageKey: "behind" },
    },
  ],
} satisfies EncounterDefinition;

import timeline from "./timeline.kdl?raw";

// Keep the display instruction in the same scoped rule used for live and replay inputs.
const example = {
  timeline,
  encounterLogRules: [
    {
      id: "movement",
      on: { eventKind: "StartsUsing", match: { abilityId: "ABCD" } },
      scope: "encounter",
      delayMs: 1000,
      alert: {
        instruction: { column: 2, kind: "arenaGrid3x3", north: "top", row: 0 },
        messageKey: "move",
      },
    },
  ],
  zoneId: "123",
} as const;

export { example };

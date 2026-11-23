import { diagram } from "$src/content/instructions";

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
        instruction: diagram.grid3x3({ column: 2, north: "top", row: 0 }),
        messageKey: "move",
      },
    },
  ],
  zoneId: "123",
} as const;

export { example };

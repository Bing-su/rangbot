import type { instructionSchema } from "$src/engine/instruction";
import type { z } from "zod";

// Cast duration deliberately selects the example direction; it is not a game mechanic.
const visualForCast = (event: {
    castTimeMs: number;
  }): {
    messageKey: string;
    instruction?: z.input<typeof instructionSchema>;
  } => {
    let destination = 0.2,
      messageKey = "moveLeft";
    if (event.castTimeMs === 5000) {
      destination = 0.8;
      messageKey = "moveRight";
    } else if (event.castTimeMs !== 3000) {
      return { messageKey: "directionUnknown" };
    }
    return {
      instruction: {
        elements: [
          { kind: "marker", position: { x: 0.5, y: 0.5 }, radius: 0.16, role: "danger" },
          { kind: "marker", position: { x: destination, y: 0.3 }, radius: 0.1, role: "safe" },
          {
            kind: "path",
            points: [
              { x: 0.5, y: 0.9 },
              { x: destination, y: 0.3 },
            ],
            role: "safe",
            width: 0.03,
          },
        ],
        kind: "canvasScene",
        reference: { kind: "screen" },
      },
      messageKey,
    };
  },
  dynamic = {
    timeline: 'timeline 1 "Dynamic instructions" { start "StartsUsing" id="ABCD"; }',
    encounterLogRules: [
      {
        id: "direction",
        on: { eventKind: "StartsUsing", match: { abilityId: "ABCD" } },
        scope: "encounter",
        delayMs: 1000,
        outputMessages: { directionUnknown: [], moveLeft: [], moveRight: [] },
        // The continuation retains this cast even if another cast arrives before its deadline.
        postRun: ({ event }: { event: { castTimeMs: number } }) => ({
          alerts: [visualForCast(event)],
        }),
      },
    ],
    zoneId: "123",
  } as const;

export { dynamic, visualForCast };

import { diagram } from "$src/content/instructions";
import type { Instruction } from "$src/engine/instruction";

// Cast duration deliberately selects the example direction; it is not a game mechanic.
interface CastVisual {
  messageKey: string;
  instruction?: Instruction;
}

const visualForCast = (event: { castTimeMs: number }): CastVisual => {
    let destination = 0.2,
      messageKey = "moveLeft";
    if (event.castTimeMs === 5000) {
      destination = 0.8;
      messageKey = "moveRight";
    } else if (event.castTimeMs !== 3000) {
      return { messageKey: "directionUnknown" };
    }
    return {
      instruction: diagram.screen([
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
      ]),
      messageKey,
    };
  },
  dynamic = {
    messageContract: { directionUnknown: [], moveLeft: [], moveRight: [] },
    timeline: 'timeline 2 "Dynamic instructions" { start "StartsUsing" id="ABCD";}',
    encounterLogRules: [
      {
        id: "direction",
        on: { eventKind: "StartsUsing", match: { abilityId: "ABCD" } },
        scope: "encounter",
        delayMs: 1000,
        // The continuation retains this cast even if another cast arrives before its deadline.
        postRun: ({ event }: { event: { castTimeMs: number } }) => ({
          alerts: [visualForCast(event)],
        }),
      },
    ],
    zoneId: "123",
  } as const;

export { dynamic, visualForCast };

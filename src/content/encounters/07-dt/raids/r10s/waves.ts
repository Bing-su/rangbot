import { type EncounterTriggers, type RuleContext, callout, rotate8 } from "$src/content/api";

import type { Cardinal, State } from "./state";

export function waveDirection(x: number, y: number): Cardinal | undefined {
  if (x === 100 && y === 100) {
    return undefined;
  }
  const cardinals = ["N", "E", "S", "W"] as const;
  // Use the source's four-sector rounding directly to preserve intercardinal ties.
  const index = Math.round(2 - (2 * Math.atan2(x - 100, y - 100)) / Math.PI) % 4;
  return cardinals[index];
}

function observedWaveDirection({ event, world }: RuleContext<"Tether", State>) {
  const actor = world.actorPosition(event.targetId, { maxAgeMs: 30000 });
  return actor.kind === "available"
    ? waveDirection(actor.observation.event.x, actor.observation.event.y)
    : undefined;
}

export const waveTriggers = [
  {
    id: "wave-direction",
    eventKind: "Tether",
    match: { source: "Deep Blue", id: "0174" },
    delayMs: 100,
    postRun: (context) => {
      const { state } = context;
      const direction = observedWaveDirection(context);
      return direction === undefined
        ? { state: { ...state, waveDirection: "unknown" }, diagnostic: "insufficientEvidence" }
        : { state: { ...state, waveDirection: direction } };
    },
  },
  {
    id: "snaking-wave-cone",
    eventKind: "Tether",
    match: { source: "Deep Blue", id: "0174" },
    condition: ({ state }) => state.phase === "snaking",
    delayMs: 100,
    suppressMs: 9999000,
    postRun: (context) => {
      const wave = observedWaveDirection(context);
      if (wave === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout("waveCone", {
            severity: "info",
            durationMs: 10200,
            values: { wave, cone: rotate8(wave, 4) },
          }),
        ],
      };
    },
  },
  {
    id: "sick-swell",
    eventKind: "StartsUsingExtra",
    match: { id: "B5CE" },
    delayMs: 1000,
    postRun: ({ event, state }) => {
      const wave = state.waveDirection;
      if (wave === "unknown") {
        return {
          alerts: [callout("swellUnknown")],
          diagnostic: "insufficientEvidence",
        };
      }
      let avoid = "middle";
      if (wave === "E" || wave === "W") {
        if (event.y < 95) {
          avoid = "N";
        } else if (event.y > 105) {
          avoid = "S";
        }
      } else if (event.x < 95) {
        avoid = "W";
      } else if (event.x > 105) {
        avoid = "E";
      }
      return { alerts: [callout("sickSwell", { values: { wave, avoid } })] };
    },
  },
] satisfies EncounterTriggers<State>;

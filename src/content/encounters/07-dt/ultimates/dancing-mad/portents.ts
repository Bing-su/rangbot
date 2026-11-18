import { type Direction16, type EncounterTriggers, callout, isYou } from "$src/content/api";

import { inP1 } from "./phase";
import { readDancingMadOptions } from "./settings";
import type { PortentArrow, State } from "./state";

const arrows: Readonly<Partial<Record<string, PortentArrow>>> = {
  "130C": "up",
  "130D": "down",
  "130E": "right",
  "130F": "left",
  "13D7": "up",
  "13D8": "down",
  "13D9": "right",
  "13DA": "left",
};

// First position is absolute. The second direction is relative to that position.
const positions: Readonly<
  Partial<
    Record<
      string,
      {
        clockwise: readonly [Direction16, Direction16];
        filipino: readonly [Direction16, Direction16, ("Inside" | "Outside")?];
      }
    >
  >
> = {
  "up/up": { clockwise: ["W", "S"], filipino: ["SE", "N", "Outside"] },
  "down/down": { clockwise: ["E", "N"], filipino: ["NW", "S", "Outside"] },
  "right/right": { clockwise: ["N", "W"], filipino: ["SW", "E", "Outside"] },
  "left/left": { clockwise: ["S", "E"], filipino: ["NE", "W", "Outside"] },
  "down/left": { clockwise: ["ESE", "S"], filipino: ["WSW", "E"] },
  "down/right": { clockwise: ["NE", "W"], filipino: ["SE", "S", "Inside"] },
  "right/up": { clockwise: ["NW", "S"], filipino: ["NE", "E", "Inside"] },
  "right/down": { clockwise: ["NNE", "E"], filipino: ["SSE", "N"] },
  "left/up": { clockwise: ["SSW", "W"], filipino: ["NNW", "S"] },
  "left/down": { clockwise: ["SE", "N"], filipino: ["SW", "W", "Inside"] },
  "up/right": { clockwise: ["WNW", "N"], filipino: ["ENE", "W"] },
  "up/left": { clockwise: ["SW", "E"], filipino: ["NW", "N", "Inside"] },
};

function pairCallout(
  first: PortentArrow,
  second: PortentArrow,
  strategy: "none" | "clockwise" | "filipino",
) {
  const plan = positions[`${first}/${second}`];
  if (strategy !== "none" && plan !== undefined) {
    const [start, next, zone] = plan[strategy];
    return callout(`portentPlan${zone ?? ""}`, {
      severity: "info",
      durationMs: 7000,
      values: { start, next },
    });
  }
  return callout(first === second ? "portentSame" : "portentPair", {
    severity: "info",
    durationMs: 7000,
    values: first === second ? { first } : { first, second },
  });
}

export const portentTriggers: EncounterTriggers<State> = [
  {
    id: "tele-portent-pair",
    eventKind: "GainsEffect",
    condition: (context) => context.event.effectId in arrows && inP1(context) && isYou(context),
    postRun: ({ event, context, state }) => {
      const arrow = arrows[event.effectId];
      const slot = event.durationMs < 8000 ? "first" : "second";
      if (arrow === undefined || state.portents[slot] === arrow) {
        return undefined;
      }
      const portents = { ...state.portents, [slot]: arrow };
      const next = { ...state, portents };
      if (portents.first === undefined || portents.second === undefined) {
        return { state: next };
      }
      const { teleportent } = readDancingMadOptions(context.options);
      return { state: next, alerts: [pairCallout(portents.first, portents.second, teleportent)] };
    },
  },
  {
    id: "tele-portent-move-away",
    eventKind: "LosesEffect",
    condition: (context) => context.event.effectId in arrows && inP1(context) && isYou(context),
    postRun: ({ state }) => {
      if (state.portents.first === undefined) {
        return { state: { ...state, portents: {} } };
      }
      return {
        state: { ...state, portents: {} },
        alerts: [callout("portentMoveAway", { durationMs: 3000 })],
      };
    },
  },
];

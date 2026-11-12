import { type EncounterTriggers, callout } from "$src/content/api";

import { sequenceAlert } from "./mechanics";
import type { State } from "./state";

export const blasts = [
  {
    id: "blast-sequence-start",
    eventKind: "StartsUsing",
    match: {
      abilityId: ["92AD", "92B0", "9B4F", "9B55", "9B56", "9B57"],
      source: "Wicked Thunder",
    },
    updateState: ({ event, state }) => {
      let expectedBlasts = 5;
      if (event.abilityId === "92AD" || event.abilityId === "92B0") {
        expectedBlasts = 3;
      }
      if (event.abilityId === "9B4F" || event.abilityId === "9B55") {
        expectedBlasts = 4;
      }
      return { ...state, expectedBlasts, blasts: [] };
    },
  },
  {
    id: "blast-sequence-collect",
    eventKind: "GainsEffect",
    match: { effectId: "B9A", count: ["2D3", "2D4"] },
    condition: ({ state }) => state.expectedBlasts > 0,
    postRun: ({ event, state }) => {
      const directions = [...state.blasts, event.count === "2D3" ? ("S" as const) : ("N" as const)];
      const ready = directions.length === state.expectedBlasts;
      let durationMs = 23200;
      if (state.expectedBlasts === 3) {
        durationMs = 14400;
      }
      if (state.expectedBlasts === 4) {
        durationMs = 18900;
      }
      return {
        state: { ...state, blasts: directions, expectedBlasts: ready ? 0 : state.expectedBlasts },
        alerts: ready ? [sequenceAlert(directions, { durationMs })] : [],
      };
    },
  },
  {
    id: "wicked-cannon",
    eventKind: "ActionEffect",
    match: {
      abilityId: ["4E40", "9BBE", "9A2F", "9BAC", "92AE", "92AF"],
      source: "Wicked Thunder",
    },
    suppressMs: 1000,
    postRun: ({ state }) => {
      const [current, next] = state.blasts;
      return {
        state: { ...state, blasts: state.blasts.slice(1), expectedBlasts: 0 },
        alerts:
          next === undefined
            ? []
            : [
                callout(`global.dir${next}`, {
                  severity: current === next ? "info" : "alert",
                  durationMs: 2000,
                }),
              ],
      };
    },
  },
] satisfies EncounterTriggers<State>;

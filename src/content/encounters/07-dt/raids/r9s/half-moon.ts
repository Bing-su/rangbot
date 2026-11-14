import { type EncounterTriggers, callout, cardinals } from "$src/content/api";

import { type CoffinLane, type State, coffinLanes } from "./state";

type Cardinal = "N" | "E" | "S" | "W";

function safeLane(candidates: readonly CoffinLane[], direction: Cardinal): string {
  const side = candidates.filter((lane) => {
    if (direction === "W") {
      return lane.endsWith("West");
    }
    if (direction === "E") {
      return lane.endsWith("East");
    }
    return true;
  });
  if (side.length === 0) {
    return "unknown";
  }
  if (side.every((lane) => lane.startsWith("inner"))) {
    return "inside";
  }
  if (side.every((lane) => lane.startsWith("outer"))) {
    return "outside";
  }
  return side.find((lane) => lane.startsWith("inner")) ?? "unknown";
}

export const halfMoonTriggers = [
  {
    id: "coffinfiller",
    eventKind: "StartsUsingExtra",
    match: { id: ["B368", "B369", "B36A"] },
    suppressMs: ({ state }) => (state.coffins.length === 0 ? 0 : 5000),
    updateState: ({ event, state }) => {
      let danger: CoffinLane = "outerEast";
      if (event.x < 95) {
        danger = "outerWest";
      } else if (event.x < 100) {
        danger = "innerWest";
      } else if (event.x < 105) {
        danger = "innerEast";
      }
      return { ...state, coffins: [...state.coffins, danger] };
    },
  },
  {
    id: "half-moon",
    eventKind: "StartsUsingExtra",
    match: { id: ["B377", "B379", "B37B", "B37D"] },
    delayMs: 300,
    postRun: ({ event, state }) => {
      const big = event.id === "B379" || event.id === "B37D";
      const firstRight = event.id === "B377" || event.id === "B379";
      if (state.coffins.length < 2) {
        if (!big) {
          return {
            state: { ...state, coffins: [] },
            alerts: [callout(firstRight ? "global.rightThenLeft" : "global.leftThenRight")],
          };
        }
        return {
          state: { ...state, coffins: [] },
          alerts: [
            callout("halfMoonBig", {
              values: {
                first: firstRight ? "right" : "left",
                second: firstRight ? "left" : "right",
              },
            }),
          ],
        };
      }

      const heading = ((Math.round(2 - (event.heading * 2) / Math.PI) % 4) + 4) % 4;
      const first = cardinals[(heading + 2) % 4];
      const second = cardinals[heading];
      if (first === undefined || second === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        state: { ...state, coffins: [] },
        alerts: [
          callout(big ? "halfMoonCombinedBig" : "halfMoonCombined", {
            values: {
              first,
              second,
              coffin1: safeLane(
                coffinLanes.filter((lane) => !state.coffins.includes(lane)),
                first,
              ),
              coffin2: safeLane(
                coffinLanes.filter((lane) => state.coffins.includes(lane)),
                second,
              ),
            },
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;

import { type EncounterTriggers, callout, isYou } from "$src/content/api";
import { trainCleaveDirection } from "$src/content/encounters/07-dt/trials/doomtrain-geometry";

import type { State } from "./state";

const travel = {
  slow: { angle: 3.122, radiansPerMs: 0.0005666 },
  fast: { angle: 4.1697, radiansPerMs: 0.00061112 },
};

const addTriggers = [
  {
    id: "train-speed",
    eventKind: "ActorMove",
    match: { moveType: ["0096", "00FA"] },
    condition: ({ state, event, world }) =>
      state.trainDirection === null &&
      (state.train === null || world.actor(state.train.id).matches(event.id)),
    updateState: ({ state, event }) => ({
      ...state,
      train: { id: event.id, speed: event.moveType === "0096" ? "slow" : "fast" },
    }),
  },
  {
    id: "predict-train-cleave",
    eventKind: "headMarker",
    match: { markerId: "027F" },
    postRun: ({ state, world, nowMs }) => {
      const { train } = state;
      if (train === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const position = world.actorPosition(train.id, { maxAgeMs: 30000 });
      if (position.kind !== "available") {
        return { diagnostic: "insufficientEvidence" };
      }
      const { event, elapsedMs } = position.observation;
      const direction = trainCleaveDirection(event, nowMs - elapsedMs, travel[train.speed]);
      if (direction === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        state: { ...state, trainDirection: direction },
        alerts: [callout("trainDirection", { severity: "info", values: { direction } })],
      };
    },
  },
  {
    id: "personal-add-cleave",
    eventKind: "headMarker",
    match: { markerId: "019C" },
    condition: isYou,
    suppressMs: 1000,
    updateState: ({ state }) => ({ ...state, cleaveOnMe: true }),
  },
  {
    id: "add-assignment",
    eventKind: "headMarker",
    match: { markerId: ["027D", "027E"] },
    postRun: ({ state, event }) => {
      const group = event.markerId === "027D" ? "healers" : "spread";
      const assignment = state.cleaveOnMe ? "cleave" : group;
      return {
        state: { ...state, cleaveOnMe: false, trainDirection: null },
        alerts: [
          callout("trainAssignment", {
            severity: "info",
            durationMs: 6500,
            values: { direction: state.trainDirection ?? "Unknown", assignment },
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;

export { addTriggers };

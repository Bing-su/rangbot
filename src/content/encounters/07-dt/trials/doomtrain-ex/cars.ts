import { type EncounterTriggers, type RuleContext, callout } from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

import type { State } from "./state";

const turrets = ["B271", "B272", "B273", "B276"] as const;

function expressMessage(state: RuleContext<"StartsUsing", State>["state"]) {
  if (state.phase === "car1") {
    return "expressFirstCar";
  }
  if (state.phase === "car2") {
    return "expressSecondCar";
  }
  return state.car6Count === 3 ? "expressThenBusters" : "expressLastCar";
}

function express({ state, event }: RuleContext<"StartsUsing", State>) {
  const movement = event.abilityId === "B266" ? "push" : "pull";
  return {
    state: {
      ...state,
      car2Count: state.car2Count + Number(state.phase === "car2"),
      car6Count: state.car6Count + Number(state.phase === "car6"),
    },
    alerts: [
      callout(expressMessage(state), {
        severity: "info",
        durationMs: 11100,
        values: {
          movement,
          stored: state.stored ?? "unknown",
          side: state.turretSide ?? "unknown",
        },
      }),
    ],
  };
}

const carTriggers = [
  {
    id: "stored-pairs-spread",
    eventKind: "StartsUsing",
    match: { abilityId: ["B25F", "B260"] },
    postRun: ({ state, event }) => {
      const stored = event.abilityId === "B260" ? "pairs" : "spread";
      return {
        state: { ...state, stored },
        alerts: [callout("storedMechanic", { severity: "info", values: { stored } })],
      };
    },
  },
  {
    id: "turret-side",
    eventKind: "StartsUsing",
    match: { abilityId: turrets },
    suppressMs: 1000,
    updateState: ({ state, event }) => {
      if (!hasCoordinate(event.x)) {
        return { ...state, turretSide: null };
      }
      return { ...state, turretSide: event.x < 100 ? "west" : "east" };
    },
  },
  {
    id: "car-two-turret-tankbusters",
    eventKind: "StartsUsing",
    match: { abilityId: turrets },
    condition: ({ state }) => state.phase === "car2" && state.car2Count === 1,
    postRun: ({ state }) => ({
      state: { ...state, car2Count: state.car2Count + 1 },
      alerts: [
        callout("turretsThenBusters", {
          severity: "info",
          durationMs: 9200,
          values: { side: state.turretSide ?? "unknown" },
        }),
      ],
    }),
  },
  {
    id: "car-six-turret",
    eventKind: "StartsUsing",
    match: { abilityId: turrets },
    condition: ({ state }) => state.phase === "car6",
    suppressMs: 1000,
    postRun: ({ state }) => {
      const { turretSide, car6Count } = state;
      const next = { ...state, car6Count: car6Count + 1 };
      const followup = { east: "upAndDodge", west: "downAndDodge" } as const;
      const key = car6Count === 0 ? "turretAvoid" : followup[turretSide ?? "east"];
      return {
        state: next,
        alerts: [
          callout(turretSide === null ? "dodgeTurrets" : key, {
            severity: "info",
            durationMs: 6700,
            values: { side: turretSide ?? "unknown" },
          }),
        ],
      };
    },
  },
  {
    id: "express-windpipe",
    eventKind: "StartsUsing",
    match: { abilityId: ["B266", "B280"] },
    condition: ({ state }) =>
      state.phase === "car1" || state.phase === "car2" || state.phase === "car6",
    postRun: express,
  },
  {
    id: "psychokinesis",
    eventKind: "StartsUsing",
    match: { abilityId: "B264" },
    postRun: ({ state }) => {
      const psychokinesisCount = state.psychokinesisCount + 1;
      const busters = state.phase !== "car6" && psychokinesisCount === 2;
      const key = busters ? "spreadThenBusters" : "spreadThenBait";
      return {
        state: { ...state, psychokinesisCount },
        alerts: [callout(key, { severity: "info", durationMs: 7000 })],
      };
    },
  },
] satisfies EncounterTriggers<State>;

export { carTriggers };

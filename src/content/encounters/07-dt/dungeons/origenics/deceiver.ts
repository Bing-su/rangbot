import { type EncounterTriggers, callout, responses } from "$src/content/api";

import type { State } from "./encounter";

type Side = "east" | "west";
type Lane = "farNorth" | "middleNorth" | "middleSouth" | "farSouth";
export type TurretState = {
  sawDroids: boolean;
  turretSide: Side | null;
  flickering: Record<Side, Lane[]>;
};

const boss = "Deceiver";

function turretLane(y: number): Lane {
  const row = Math.round(y);
  if (row < -155) {
    return "farNorth";
  }
  if (row < -145) {
    return "middleNorth";
  }
  if (row < -135) {
    return "middleSouth";
  }
  return "farSouth";
}

function laserLash({
  turretSide,
  flickering,
}: Readonly<{
  turretSide: Side | null;
  flickering: Readonly<Record<Side, readonly Lane[]>>;
}>) {
  if (turretSide === null || flickering[turretSide].length !== 2) {
    return callout("flickeringTurrets");
  }
  const lanes = flickering[turretSide];
  const middleNorth = lanes.includes("middleNorth");
  const middleSouth = lanes.includes("middleSouth");
  let message = "farLanes";
  if (middleNorth && middleSouth) {
    message = "middleLanes";
  } else if (middleNorth || middleSouth) {
    message = middleNorth ? "middleNorthLane" : "middleSouthLane";
  }
  return callout(message, { values: { side: turretSide } });
}

export const deceiver = [
  {
    id: "electrowave",
    eventKind: "StartsUsing",
    match: { abilityId: "8E13", source: boss },
    response: responses.aoe(),
  },
  {
    id: "bionic-thrash",
    eventKind: "StartsUsing",
    match: { abilityId: ["8E10", "8E11"], source: boss },
    postRun: ({ event, state }) => {
      const safe = event.abilityId === "8E10" ? "frontRight" : "frontLeft";
      const timing = { durationMs: 8000 };
      return {
        alerts: [
          state.sawDroids
            ? callout("thrashWithDroids", { ...timing, values: { safe } })
            : callout("thrash." + safe, timing),
        ],
      };
    },
  },
  {
    id: "initial-synchroshot",
    eventKind: "StartsUsing",
    match: { abilityId: "8E15", source: "Origenics Sentry G9" },
    condition: ({ state }) => !state.sawDroids,
    updateState: ({ state }) => ({ ...state, sawDroids: true }),
    suppressMs: 2000,
    alert: callout("flickeringDroid", { severity: "info" }),
  },
  {
    id: "flickering-turret",
    eventKind: "StartsUsingExtra",
    match: { id: "8E4A" },
    updateState: ({ event, state }) => {
      if (event.x === -172 || event.x === 0) {
        return state;
      }
      const turretSide = event.x < -172 ? "west" : "east";
      const lane = turretLane(event.y);
      const flickering = state.flickering[turretSide];
      if (flickering.includes(lane)) {
        return state;
      }
      return {
        ...state,
        turretSide,
        flickering: { ...state.flickering, [turretSide]: [...flickering, lane] },
      };
    },
  },
  {
    id: "laser-lash",
    eventKind: "ActionEffect",
    match: { abilityId: "8E4A", source: boss },
    suppressMs: 2000,
    postRun: ({ state }) => ({ alerts: [laserLash(state)] }),
  },
  {
    id: "surge",
    eventKind: "StartsUsing",
    match: { abilityId: "8E0F", source: boss },
    alert: callout("knockbackIntoRealTurret", { durationMs: 10000 }),
  },
  {
    id: "surge-far-north",
    eventKind: "StartsUsing",
    match: { abilityId: "8E0F", source: boss },
    delayMs: 2500,
    postRun: ({ state }) => {
      const eastFlickers = state.flickering.east.includes("farNorth");
      const westFlickers = state.flickering.west.includes("farNorth");
      if (eastFlickers === westFlickers) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout(eastFlickers ? "northLaneKnockbackLeft" : "northLaneKnockbackRight", {
            severity: "info",
            durationMs: 6000,
          }),
        ],
      };
    },
  },
  {
    id: "surge-resolved",
    eventKind: "ActionEffect",
    match: { abilityId: "8E0F", source: boss },
    updateState: ({ state }) => ({
      ...state,
      turretSide: null,
      flickering: { east: [], west: [] },
    }),
  },
] satisfies EncounterTriggers<State>;

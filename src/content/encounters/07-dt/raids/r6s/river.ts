import { type EncounterTriggers, bearingRadians, callout, direction8 } from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

import type { State } from "./state";

const center = { x: 100, y: 100 };
const locations = [
  "49",
  "4A",
  "4B",
  "4C",
  "4D",
  "4E",
  "4F",
  "50",
  "51",
  "52",
  "53",
  "54",
  "55",
  "56",
  "57",
  "58",
  "59",
  "5A",
  "5B",
  "5C",
  "5D",
  "5E",
  "5F",
  "60",
] as const;
const nextCloud = {
  NE: { cw: "S", ccw: "NW" },
  S: { cw: "NW", ccw: "NE" },
  NW: { cw: "NE", ccw: "S" },
} as const;

export const river = [
  {
    id: "tempest-spawn",
    eventKind: "AddedCombatant",
    match: { npcNameId: "13827" },
    condition: ({ state }) => state.cloud === null,
    postRun: ({ event, state }) => {
      if (!hasCoordinate(event.x) || !hasCoordinate(event.y)) {
        return {
          diagnostic: "insufficientEvidence",
          alerts: [callout("cloudUnknown", { severity: "info" })],
        };
      }
      const angle = bearingRadians(center, { x: event.x, y: event.y });
      const dir = angle === undefined ? undefined : direction8(angle);
      if (angle === undefined || (dir !== "NE" && dir !== "NW" && dir !== "S")) {
        return {
          diagnostic: "insufficientEvidence",
          alerts: [callout("cloudUnknown", { severity: "info" })],
        };
      }
      return {
        state: { ...state, cloud: { id: event.id, angle, explosions: 0, waitingForMove: false } },
        alerts: [callout("cloud", { severity: "info", values: { dir } })],
      };
    },
  },
  {
    id: "tempest-move",
    eventKind: "ActorMove",
    condition: ({ event, state }) => state.cloud?.id === event.id && state.cloud.waitingForMove,
    postRun: ({ event, state }) => {
      const cloud = state.cloud;
      const angle = bearingRadians(center, event);
      if (cloud === null || angle === undefined) {
        return {};
      }
      const from = direction8(cloud.angle);
      if (from !== "NE" && from !== "NW" && from !== "S") {
        return { diagnostic: "insufficientEvidence" };
      }
      const delta = angle - cloud.angle;
      const signed = Math.atan2(Math.sin(delta), Math.cos(delta));
      if (Math.abs(signed) < 0.0001) {
        return {};
      }
      const turn = signed > 0 ? "cw" : "ccw";
      const dir = nextCloud[from][turn];
      return {
        state: { ...state, cloud: { ...cloud, waitingForMove: false } },
        alerts: [
          callout(turn === "cw" ? "cloudCw" : "cloudCcw", { severity: "info", values: { dir } }),
        ],
      };
    },
  },
  {
    id: "tempest-explosion",
    eventKind: "StartsUsing",
    match: { abilityId: "A69B" },
    condition: ({ state }) => state.cloud !== null,
    updateState: ({ event, state }) => {
      const cloud = state.cloud;
      if (cloud === null || !hasCoordinate(event.x) || !hasCoordinate(event.y)) {
        return state;
      }
      const angle = bearingRadians(center, { x: event.x, y: event.y });
      if (angle === undefined) {
        return state;
      }
      const explosions = cloud.explosions + 1;
      return { ...state, cloud: { ...cloud, angle, explosions, waitingForMove: explosions < 5 } };
    },
  },
  {
    id: "tempest-removed",
    eventKind: "RemovedCombatant",
    condition: ({ event, state }) => state.cloud?.id === event.id,
    updateState: ({ state }) => ({ ...state, cloud: null }),
  },
  {
    id: "first-towers-gone",
    eventKind: "MapEffect",
    match: { location: locations, flags: "00080004" },
    condition: ({ state }) => !state.firstTowersGone,
    updateState: ({ state }) => ({ ...state, firstTowersGone: true }),
  },
  {
    id: "second-towers",
    eventKind: "MapEffect",
    match: { location: locations, flags: "00020001" },
    condition: ({ state, event }) =>
      state.firstTowersGone && state.towers.length < 8 && !state.towers.includes(event.location),
    postRun: ({ state, event }) => {
      const towers = [...state.towers, event.location];
      const next = { ...state, towers };
      if (towers.length < 8) {
        return { state: next };
      }
      const nw = towers.filter((id) => Number.parseInt(id, 16) <= 0x50).length;
      const ne = towers.filter(
        (id) => Number.parseInt(id, 16) > 0x50 && Number.parseInt(id, 16) <= 0x58,
      ).length;
      let key = "unknown";
      if (nw + ne === 0) {
        key = "towersSouth";
      } else if (nw === 4) {
        key = "towersNW";
      } else if (ne === 4) {
        key = "towersNE";
      }
      return { state: next, alerts: [callout(key, { severity: "info" })] };
    },
  },
] satisfies EncounterTriggers<State>;

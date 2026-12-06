import {
  type Direction8,
  bearingRadians,
  callout,
  direction8,
  directions8,
  hasCoordinate,
  onCast,
  responses,
  rotate8,
} from "$src/content/api";

import type { Trigger } from "./settings";
import { type Gaiaochos, type State, pallas } from "./state";

const rayCenter = { x: 100, y: 90 };
const secondRayDirections = {
  N: ["W", "E"],
  NE: ["NW", "SE"],
  E: ["N", "S"],
  SE: ["NE", "SW"],
  S: ["W", "E"],
  SW: ["NW", "SE"],
  W: ["N", "S"],
  NW: ["NE", "SW"],
} as const satisfies Record<Direction8, readonly [Direction8, Direction8]>;
const geocentrismCast = new Map<string, NonNullable<Gaiaochos["geocentrism"]>>([
  ["8329", "vertical"],
  ["832A", "circle"],
  ["832B", "horizontal"],
]);
const inGaiaochos = (state: Readonly<State>) =>
  state.phase === "gaiaochos1" || state.phase === "gaiaochos2";

function safePair(first: Direction8, second: Direction8) {
  return callout("raySafe", { severity: "info", values: { first, second } });
}

function firstRay(state: Readonly<State>, cloneId: string | undefined, direction: Direction8) {
  if (cloneId === undefined || Object.keys(state.gaiaochos.clones).length >= 3) {
    return {};
  }
  const clones = { ...state.gaiaochos.clones, [cloneId]: direction };
  const positions = Object.values(clones);
  const next = { ...state, gaiaochos: { ...state.gaiaochos, clones } };
  if (positions.length < 3) {
    return { state: next };
  }
  const unsafe = new Set(positions.flatMap((position) => [position, rotate8(position, 4)]));
  const safe = directions8.filter((position) => !unsafe.has(position));
  const [earlier, later] = safe;
  const alerts =
    earlier === undefined || later === undefined || safe.length !== 2
      ? []
      : [earlier < later ? safePair(earlier, later) : safePair(later, earlier)];
  return { state: next, alerts };
}

export const gaiaochosTriggers = [
  onCast(
    "gaiaochos-aoe",
    { abilityId: "8326", source: pallas },
    responses.bigAoe({ severity: "alert" }),
  ),
  {
    id: "summon-darkness-preposition",
    eventKind: "StartsUsing",
    match: { abilityId: "832F", source: pallas },
    condition: ({ state }) => !state.gaiaochos.linked,
    alert: callout("stackForTethers", { severity: "info" }),
  },
  {
    id: "ultima-ray",
    eventKind: "StartsUsing",
    match: { abilityId: "8330", source: "Hemitheos" },
    condition: ({ state }) => inGaiaochos(state),
    postRun: ({ state, event, world }) => {
      const { x, y } = event;
      if (!hasCoordinate(x) || !hasCoordinate(y)) {
        return { diagnostic: "insufficientEvidence" };
      }
      const bearing = bearingRadians(rayCenter, { x, y });
      if (bearing === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const direction = direction8(bearing);
      if (state.phase === "gaiaochos2") {
        const [first, second] = secondRayDirections[direction];
        return { alerts: [safePair(first, second)] };
      }
      return firstRay(state, world.actor(event.sourceId).id, direction);
    },
  },
  {
    id: "geocentrism",
    eventKind: "StartsUsing",
    match: { abilityId: ["8329", "832A", "832B"], source: pallas },
    condition: ({ state }) => inGaiaochos(state),
    postRun: ({ state, event }) => {
      const geocentrism = geocentrismCast.get(event.abilityId);
      if (geocentrism === undefined) {
        return {};
      }
      if (state.phase === "gaiaochos1") {
        return { alerts: [callout(geocentrism)] };
      }
      return { state: { ...state, gaiaochos: { ...state.gaiaochos, geocentrism } } };
    },
  },
  {
    id: "gaiaochos-player-tether",
    eventKind: "Tether",
    match: { id: "0009" },
    condition: ({ state }) => inGaiaochos(state),
    postRun: ({ state, event, world }) => {
      const fromYou = world.player.matches(event.sourceId);
      if (!fromYou && !world.player.matches(event.targetId)) {
        return {};
      }
      const partner = fromYou ? event.target : event.source;
      if (state.phase === "gaiaochos1") {
        return { alerts: [callout("breakTether", { durationMs: 4000, values: { partner } })] };
      }
      return {
        state: { ...state, gaiaochos: { ...state.gaiaochos, linked: true } },
        alerts: [
          callout("breakTetherGeocentrism", {
            durationMs: 6000,
            values: { partner, geocentrism: state.gaiaochos.geocentrism ?? "unknown" },
          }),
        ],
      };
    },
  },
  {
    id: "ultima-blow-tethers",
    eventKind: "Tether",
    match: { id: "0001" },
    condition: ({ state }) => state.phase === "gaiaochos2",
    updateState: ({ state, event, world }) => {
      const target = world.actor(event.targetId).id;
      if (target === undefined || state.gaiaochos.targets.includes(target)) {
        return state;
      }
      return {
        ...state,
        gaiaochos: { ...state.gaiaochos, targets: [...state.gaiaochos.targets, target] },
      };
    },
  },
  {
    id: "ultima-blow-warning",
    eventKind: "Tether",
    match: { id: "0001" },
    condition: ({ state }) => state.phase === "gaiaochos2",
    delayMs: 500,
    suppressMs: 5000,
    task: { policy: "keepPending", cancelOn: { triggerId: "pallas-phase" } },
    postRun: ({ state, world }) => {
      const stretch = state.gaiaochos.targets.some((id) => world.player.matches(id));
      return {
        state: { ...state, gaiaochos: { ...state.gaiaochos, targets: [] } },
        alerts: [stretch ? callout("stretchTether", { severity: "info" }) : callout("blockTether")],
      };
    },
  },
] satisfies readonly Trigger[];

import {
  type EncounterTriggers,
  type Point2,
  type RelativeDirection,
  type RuleContext,
  bearingRadians,
  callout,
  direction4,
  hasCoordinate,
  isYou,
  missingPositionRequest,
  positionEvidence,
} from "$src/content/api";

import type { ActionId } from "./actions";
import type { Settings, StackOrder } from "./settings";
import { stackType } from "./stacks";
import type { Marker, State } from "./state";

const boss = "Moko the Restless";
const shadowName = "Moko's Shadow";
const shadowCenter = { x: -200, y: 0 };
const directions = new Map<string, RelativeDirection>([
  ["248", "back"],
  ["249", "left"],
  ["24A", "front"],
  ["24B", "right"],
]);
const markerMatch = { effectId: "B9A", count: ["248", "249", "24A", "24B"] } as const;
const tetherMatch = { id: "0011" } as const;
const positionTiming = { maxAgeMs: 1500, timeoutMs: 500 };

type Shadow = State["shadow"];
type World = RuleContext["world"];

function myTether(shadow: Shadow, world: World) {
  return shadow.tethers.find(({ targetId }) => world.player.matches(targetId));
}

function lastMarker(markers: readonly Marker[], sourceId: string) {
  for (let index = markers.length - 1; index >= 0; index -= 1) {
    const marker = markers[index];
    if (marker?.id === sourceId) {
      return marker.direction;
    }
  }
  return undefined;
}

function markerFor(markers: readonly Marker[], sourceId: string) {
  return markers.find((marker) => marker.id === sourceId)?.direction;
}

function groupTethers(shadow: Shadow, world: World, order: StackOrder) {
  const [first, second] = shadow.tethers;
  if (
    first === undefined ||
    second === undefined ||
    shadow.tethers.length !== 2 ||
    shadow.directions.length !== 2
  ) {
    return {};
  }
  const group = stackType(world, [first, second], order);
  const tether = myTether(shadow, world);
  if (tether === undefined) {
    return { alerts: [callout("unmarkedTether", { durationMs: 4000, values: { group } })] };
  }
  const direction = markerFor(shadow.directions, tether.sourceId);
  return direction === undefined
    ? {}
    : {
        alerts: [
          callout("groupTether", {
            durationMs: 4000,
            severity: "alarm",
            values: { direction, group },
          }),
        ],
      };
}

function sameArenaSide(shadow: Shadow, source: Readonly<{ x: number | ""; y: number | "" }>) {
  if (shadow.axis === null || shadow.accursedEdge === null) {
    return false;
  }
  const { axis, accursedEdge } = shadow;
  const sourcePosition = source[axis];
  return (
    hasCoordinate(sourcePosition) &&
    (accursedEdge[axis] - shadowCenter[axis]) * (sourcePosition - shadowCenter[axis]) >= 0
  );
}

function soldierSafePosition(point: Point2) {
  const x = point.x - shadowCenter.x;
  const y = point.y - shadowCenter.y;
  const east = x > 0;
  const north = y < 0;
  if (Math.abs(x) > Math.abs(y)) {
    const southSafe = east ? "SE" : "SW";
    const northSafe = east ? "NE" : "NW";
    return north ? southSafe : northSafe;
  }
  const westSafe = north ? "SW" : "NW";
  const eastSafe = north ? "SE" : "NE";
  return east ? westSafe : eastSafe;
}

function soldierPair(shadow: Shadow, world: World) {
  const mine = myTether(shadow, world);
  if (mine === undefined) {
    return {};
  }
  const latest = shadow.directions.slice(4);
  const direction = markerFor(latest, mine.sourceId);
  if (direction !== "left" && direction !== "right") {
    return {};
  }
  const other = latest.filter(
    (marker) => marker.id !== mine.sourceId && marker.direction === direction,
  );
  const [partner] = other;
  const tether =
    partner === undefined
      ? undefined
      : shadow.tethers.find(({ sourceId }) => sourceId === partner.id);
  if (other.length !== 1 || tether === undefined) {
    return {};
  }
  const group = stackType(world, [mine, tether], "rolesPartners");
  return { alerts: [callout("soldierTether", { durationMs: 5000, values: { direction, group } })] };
}

export function shadowRules(idFor: ActionId): EncounterTriggers<State, never, Settings> {
  const fleetingCast = "85C2";
  const doubleCast = "85C8";
  return [
    {
      id: "iai-giri-cleanup",
      eventKind: "StartsUsing",
      match: { abilityId: [fleetingCast, doubleCast] },
      suppressMs: 5000,
      updateState: ({ state, event, nowMs }) => ({
        ...state,
        shadow: {
          ...state.shadow,
          opening: {
            kind: event.abilityId === fleetingCast ? "fleeting" : "double",
            expiresAtMs: nowMs + event.castTimeMs + 2500,
          },
          tethers: [],
          directions: [],
          accursedEdge: null,
          axis: null,
        },
      }),
    },
    {
      id: "iai-giri-tethers",
      eventKind: "Tether",
      match: tetherMatch,
      updateState: ({ state, event }) => {
        const { sourceId, targetId, target } = event;
        const tethers = state.shadow.tethers.filter((tether) => tether.sourceId !== sourceId);
        return {
          ...state,
          shadow: { ...state.shadow, tethers: [...tethers, { sourceId, targetId, target }] },
        };
      },
    },
    {
      id: "shadow-directions",
      eventKind: "GainsEffect",
      match: markerMatch,
      updateState: ({ state, event }) => {
        const direction = directions.get(event.count);
        return direction === undefined
          ? state
          : {
              ...state,
              shadow: {
                ...state.shadow,
                directions: [...state.shadow.directions, { id: event.targetId, direction }],
              },
            };
      },
    },
    {
      id: "accursed-edge",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("85DA") },
      condition: isYou,
      updateState: ({ state, event }) => {
        const { x, y } = event.targetSnapshot;
        return hasCoordinate(x) && hasCoordinate(y)
          ? { ...state, shadow: { ...state.shadow, accursedEdge: { x, y } } }
          : state;
      },
    },
    {
      id: "fleeting-iai-giri",
      eventKind: "Tether",
      match: tetherMatch,
      condition: ({ state, nowMs }) =>
        state.shadow.opening?.kind === "fleeting" && nowMs <= state.shadow.opening.expiresAtMs,
      delayMs: 500,
      task: { cancelOn: { triggerId: "iai-giri-cleanup" } },
      postRun: ({ state, world }) => {
        const [tether] = state.shadow.tethers;
        const [marker] = state.shadow.directions;
        if (
          tether === undefined ||
          marker === undefined ||
          state.shadow.tethers.length !== 1 ||
          state.shadow.directions.length !== 1
        ) {
          return {};
        }
        const direction = marker.direction;
        const warning = world.player.matches(tether.targetId)
          ? callout("tetherOnYou", { severity: "alarm", durationMs: 7000, values: { direction } })
          : callout("tetherOnPlayer", {
              severity: "info",
              durationMs: 7000,
              values: { direction, player: tether.target || "???" },
            });
        return { alerts: [warning] };
      },
    },
    {
      id: "double-shadow-initial",
      eventKind: "Tether",
      match: tetherMatch,
      condition: ({ state, nowMs }) =>
        !state.shadow.soldiers &&
        state.shadow.opening?.kind === "double" &&
        nowMs <= state.shadow.opening.expiresAtMs,
      delayMs: 500,
      suppressMs: 1000,
      task: { cancelOn: { triggerId: "iai-giri-cleanup" } },
      postRun: ({ state, world, context }) =>
        groupTethers(state.shadow, world, context.options.stackOrder),
    },
    {
      id: "oni-claw",
      eventKind: "GainsEffect",
      match: { effectId: "808", count: "257" },
      suppressMs: 1000,
      request: ({ world, event }) =>
        missingPositionRequest(
          world,
          [world.actor(event.targetId).reference],
          positionTiming,
          positionTiming,
        ),
      postRun: ({ state, world, event, query }) => {
        const point = positionEvidence(world, event.targetId, positionTiming, query);
        const bearing = point === undefined ? undefined : bearingRadians(shadowCenter, point);
        if (bearing === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        const direction = direction4(bearing);
        const eastWest = direction === "E" || direction === "W";
        return {
          state: { ...state, shadow: { ...state.shadow, axis: eastWest ? "y" : "x" } },
          alerts: [callout(eastWest ? "northSouth" : "eastWest", { severity: "info" })],
        };
      },
    },
    {
      id: "near-far-edge",
      eventKind: "StartsUsing",
      match: { abilityId: ["85D8", "85D9"], source: boss },
      postRun: ({ state, world, event }) => {
        const tethered = myTether(state.shadow, world) !== undefined;
        if (!tethered && state.shadow.tethers.length !== 2) {
          return { diagnostic: "insufficientEvidence" };
        }
        const far = event.abilityId === "85D8";
        const tetherWarning = far ? "tetherNear" : "tetherFar";
        const baitWarning = far ? "baitFar" : "baitNear";
        return { alerts: [callout(tethered ? tetherWarning : baitWarning)] };
      },
    },
    {
      id: "second-shadow-mark",
      eventKind: "GainsEffect",
      match: markerMatch,
      condition: ({ state, event, world }) => {
        if (state.shadow.soldiers || state.shadow.directions.length <= 2) {
          return false;
        }
        const [, , third, fourth] = state.shadow.directions;
        return (
          (third !== undefined && third.direction === fourth?.direction) ||
          myTether(state.shadow, world)?.sourceId === event.targetId
        );
      },
      delayMs: 3000,
      suppressMs: 5000,
      postRun: ({ state, event }) => {
        const [, , third, fourth] = state.shadow.directions;
        const direction =
          third !== undefined && third.direction === fourth?.direction
            ? third.direction
            : directions.get(event.count);
        return direction === undefined
          ? {}
          : {
              alerts: [
                callout("shadowThen", {
                  durationMs: 5500,
                  severity: "info",
                  values: { direction },
                }),
              ],
            };
      },
    },
    {
      id: "shadow-back-tether",
      eventKind: "ActionEffect",
      match: { abilityId: "85C9", source: shadowName },
      condition: ({ state, event, world }) =>
        myTether(state.shadow, world)?.sourceId === event.sourceId,
      suppressMs: 1000,
      alert: callout("relative.back", { durationMs: 2000 }),
    },
    {
      id: "shadow-followup",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("85CA"), source: shadowName },
      condition: ({ state, world, event }) => {
        const tether = myTether(state.shadow, world);
        return tether === undefined
          ? sameArenaSide(state.shadow, event.sourceSnapshot)
          : tether.sourceId === event.sourceId;
      },
      suppressMs: 1000,
      postRun: ({ state, event }) => {
        const direction = lastMarker(state.shadow.directions, event.sourceId);
        return direction === undefined ? {} : { alerts: [callout(`shadowFollowup.${direction}`)] };
      },
    },
    {
      id: "soldiers-of-death",
      eventKind: "StartsUsing",
      match: { abilityId: "8593", source: boss },
      updateState: ({ state }) => ({ ...state, shadow: { ...state.shadow, soldiers: true } }),
    },
    {
      id: "soldiers-blue-add",
      eventKind: "GainsEffect",
      match: { effectId: "808", count: "5E" },
      request: ({ world, event }) =>
        missingPositionRequest(
          world,
          [world.actor(event.targetId).reference],
          positionTiming,
          positionTiming,
        ),
      postRun: ({ world, event, query }) => {
        const point = positionEvidence(world, event.targetId, positionTiming, query);
        return point === undefined
          ? { diagnostic: "insufficientEvidence" }
          : { alerts: [callout(`global.dir${soldierSafePosition(point)}`)] };
      },
    },
    {
      id: "soldiers-shadow-tether",
      eventKind: "GainsEffect",
      match: markerMatch,
      condition: ({ state }) => state.shadow.soldiers && state.shadow.directions.length > 4,
      delayMs: ({ state }) => (state.shadow.directions.length === 8 ? 0 : 500),
      suppressMs: 5000,
      postRun: ({ world, state }) => soldierPair(state.shadow, world),
    },
  ];
}

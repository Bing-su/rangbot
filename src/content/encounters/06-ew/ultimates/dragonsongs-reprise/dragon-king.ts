import {
  type EncounterTriggers,
  type Point2,
  type RuleContext,
  callout,
  hasCoordinate,
  isYou,
} from "$src/content/api";

import { type State, center, dragonKing } from "./state";

function rotation(first: Point2, second: Point2) {
  return Math.atan2(
    first.y * second.x - first.x * second.y,
    first.y * second.y + first.x * second.x,
  );
}

function startingGiga(boss: Point2 & { heading: number }, first: Point2) {
  const theta = Math.abs(Math.atan2(first.x, first.y)) + Math.abs(boss.heading);
  if (Math.round((theta * 180) / Math.PI) % 180 === 0) {
    return "front";
  }
  const radius = Math.hypot(boss.x - first.x, boss.y - first.y);
  const facing = {
    x: Math.round(radius * Math.sin(boss.heading)),
    y: Math.round(radius * Math.cos(boss.heading)),
  };
  const start = rotation(facing, first);
  if (start < 0) {
    return "backLeft";
  }
  return start > 0 ? "backRight" : "unknown";
}

function updateGiga(state: State["giga"], event: RuleContext<"StartsUsing", State>["event"]) {
  if (!hasCoordinate(event.x) || !hasCoordinate(event.y)) {
    return event.abilityId === "6D99" ? {} : state;
  }
  const point = { x: event.x - center.x, y: event.y - center.y };
  if (event.abilityId === "6D99") {
    return hasCoordinate(event.heading) ? { center: { ...point, heading: event.heading } } : {};
  }
  if (event.abilityId === "6D9A") {
    return { ...state, first: point };
  }
  return { ...state, second: point };
}

function personalTrinity(context: RuleContext<"GainsEffect", State>) {
  return isYou(context) && context.world.player.isRole("tank") && context.event.durationMs > 10000;
}

export const dragonKingTriggers: EncounterTriggers<State> = [
  {
    id: "flames-of-ascalon",
    eventKind: "GainsEffect",
    match: { effectId: "808", count: "12A" },
    alert: callout("global.getOut"),
  },
  {
    id: "ice-of-ascalon",
    eventKind: "GainsEffect",
    match: { effectId: "808", count: "12B" },
    alert: callout("global.getIn"),
  },
  {
    id: "trinity-dark-resist",
    eventKind: "GainsEffect",
    match: { effectId: "C40", count: "02" },
    condition: personalTrinity,
    alert: callout("darkResist.text"),
  },
  {
    id: "trinity-light-resist",
    eventKind: "GainsEffect",
    match: { effectId: "C3F", count: "02" },
    condition: personalTrinity,
    delayMs: 2500,
    alert: callout("lightResist.text"),
  },
  {
    id: "gigaflare",
    eventKind: "StartsUsing",
    match: { abilityId: ["6D99", "6D9A", "6DD2"], source: dragonKing },
    postRun: ({ state, event }) => {
      const giga = updateGiga(state.giga, event);
      const { center: boss, first, second } = giga;
      if (boss === undefined || first === undefined || second === undefined) {
        return { state: { ...state, giga } };
      }
      const radians = rotation(first, second);
      const start = startingGiga(boss, first);
      return {
        state: { ...state, giga: {} },
        alerts:
          radians === 0
            ? []
            : [
                callout("gigaflare.directions", {
                  severity: "info",
                  durationMs: 10000,
                  values: { start, rotation: radians < 0 ? "clockwise" : "counterclock" },
                }),
              ],
      };
    },
  },
];

import {
  type Direction8,
  type EncounterTriggers,
  callout,
  direction8,
  headingBearingRadians,
  rotate16,
  rotate8,
} from "$src/content/api";
import { gazePath, portalDirection } from "$src/content/encounters/07-dt/trials/enuo-geometry";

import { readOptions } from "./settings";
import type { State } from "./state";

function orbAlert(
  start: Direction8,
  darkOrbs: readonly Direction8[],
  strategy: ReturnType<typeof readOptions>["gazeOrbStrat"],
) {
  const severity = "info" as const;
  if (strategy === "tank") {
    return callout("tankOrbs", { severity, values: { direction: rotate16(start, 1) } });
  }
  const order = Array.from({ length: 8 }, (_, index) => rotate8(start, index));
  const index = Number(strategy) - 1;
  const light = order.filter((orb) => !darkOrbs.includes(orb))[index];
  const dark = order.filter((orb) => darkOrbs.includes(orb))[index];
  return light === undefined || dark === undefined
    ? undefined
    : callout("orbSoaks", { severity, values: { light, dark } });
}

const gazeTriggers = [
  {
    id: "gaze-rotation",
    eventKind: "StartsUsing",
    match: { abilityId: ["C353", "C354"], source: "Enuo" },
    updateState: ({ state, event }) => ({
      ...state,
      rotation: event.abilityId === "C353" ? "clockwise" : "counterclockwise",
    }),
  },
  {
    id: "gaze-path",
    eventKind: "StartsUsingExtra",
    match: { id: "C355" },
    suppressMs: 30000,
    delayMs: 200,
    updateState: ({ state, event }) => ({
      ...state,
      gazeCone: direction8(headingBearingRadians(event.heading)),
      darkOrbs: [],
    }),
    postRun: ({ state, event }) => {
      const { first, last } = gazePath(event.heading, state.rotation);
      return {
        alerts: [
          callout("gazePath", {
            severity: "info",
            durationMs: 11300,
            values: { first, last, rotation: state.rotation },
          }),
        ],
      };
    },
  },
  {
    id: "gaze-orbs",
    eventKind: "Tether",
    match: { id: "0196" },
    condition: ({ state }) => state.gazeCone !== null && state.darkOrbs.length < 4,
    postRun: ({ state, event, world, context }) => {
      const position = world.actorPosition(event.sourceId, { maxAgeMs: 30000 });
      if (position.kind !== "available" || state.gazeCone === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const direction = portalDirection(position.observation.event);
      if (direction === "middle" || state.darkOrbs.includes(direction)) {
        return {};
      }
      const darkOrbs = [...state.darkOrbs, direction];
      const next = { ...state, darkOrbs };
      if (darkOrbs.length < 4) {
        return { state: next };
      }
      const start = state.rotation === "clockwise" ? state.gazeCone : rotate8(state.gazeCone, -1);
      const strategy = readOptions(context.options).gazeOrbStrat;
      const alert = orbAlert(start, darkOrbs, strategy);
      return alert === undefined
        ? { state: next, diagnostic: "insufficientEvidence" }
        : { state: next, alerts: [alert] };
    },
  },
] satisfies EncounterTriggers<State>;

export { gazeTriggers };

import {
  type Direction8,
  type EncounterTriggers,
  type RuleContext,
  actionExecutionKey,
  bearingRadians,
  callout,
  direction4,
  hasCoordinate,
  rotate8,
} from "$src/content/api";

import { type State, center, source } from "./state";

function secondTorchDirection(safe: State["torchSide"], direction: Direction8) {
  if (safe === null || (direction !== "N" && direction !== "S")) {
    return undefined;
  }
  return (safe === "E") === (direction === "N") ? "left" : "right";
}

function jumpReminder({ state }: RuleContext<"StartsUsing", State>) {
  const [first, second] = state.footfalls;
  if (first === undefined || second === undefined) {
    return undefined;
  }
  const durationMs = 4000;
  const info = { severity: "info" as const, durationMs };
  if (state.trailblaze === 0) {
    const dir = second.direction;
    return first.motion === "crush"
      ? callout("footfalls.wait", { ...info, values: { dir } })
      : callout("footfalls.knockback-to", {
          ...info,
          values: { dir1: first.direction, dir2: dir },
        });
  }
  const side = secondTorchDirection(state.torchSide, second.direction);
  if (second.motion === "impact") {
    return side === undefined
      ? callout("footfalls.knockback", { durationMs, values: { dir: second.direction } })
      : callout("footfalls.knockback-side", { durationMs, values: { side } });
  }
  return side === undefined ? undefined : callout("footfalls.run", { ...info, values: { side } });
}

export const footfallsTriggers: EncounterTriggers<State> = [
  {
    id: "footfalls-bait",
    eventKind: "StartsUsing",
    match: { abilityId: ["7916", "7917"], source },
    postRun: ({ state, event }) => {
      const footfallsConcept = event.abilityId === "7917" ? "healerGroups" : "partnerStacks";
      return {
        state: {
          ...state,
          footfallsConcept,
          trailblaze: 0,
          footfalls: [],
          footfallsKey: null,
          torchSide: null,
        },
        alerts: [
          callout(footfallsConcept === "healerGroups" ? "global.healerGroups" : "partnerStacks", {
            severity: "info",
            durationMs: 12000,
          }),
        ],
      };
    },
  },
  {
    id: "footfalls-jump",
    eventKind: "ActionEffect",
    match: { abilityId: ["793C", "793D"], source },
    condition: ({ state, event }) =>
      state.footfalls.length < 2 && state.footfallsKey !== actionExecutionKey(event),
    postRun: ({ state, event }) => {
      const { x, y } = event.targetSnapshot;
      if (!hasCoordinate(x) || !hasCoordinate(y)) {
        return {};
      }
      const bearing = bearingRadians(center, { x, y });
      if (bearing === undefined) {
        return {};
      }
      const motion = event.abilityId === "793C" ? "impact" : "crush";
      const jump = direction4(bearing);
      const direction = motion === "crush" ? rotate8(jump, 4) : jump;
      const concept = state.footfallsConcept;
      return {
        state: {
          ...state,
          footfalls: [...state.footfalls, { direction, motion }],
          footfallsKey: actionExecutionKey(event),
        },
        alerts:
          state.footfalls.length === 0 && concept !== null
            ? [
                callout("footfalls.first", {
                  severity: "info",
                  durationMs: 9000,
                  values: { dir: direction, concept },
                }),
              ]
            : [],
      };
    },
  },
  {
    id: "footfalls-next",
    eventKind: "StartsUsing",
    match: { abilityId: ["7106", "7107"], source },
    condition: ({ state }) => state.trailblaze === 1,
    postRun: ({ state }) => {
      const second = state.footfalls[1];
      return {
        alerts:
          second === undefined
            ? []
            : [
                callout("footfalls.follow", {
                  severity: "info",
                  durationMs: 3900,
                  values: { dir: second.direction, motion: second.motion },
                }),
              ],
      };
    },
  },
  {
    id: "footfalls-reminder",
    eventKind: "StartsUsing",
    match: { abilityId: "793E", source },
    delayMs: ({ event }) => event.castTimeMs,
    guard: ({ state }) => !state.final,
    postRun: (context) => {
      const alert = jumpReminder(context);
      const state = context.state;
      return {
        state: { ...state, trailblaze: state.trailblaze + 1 },
        alerts: alert === undefined ? [] : [alert],
      };
    },
  },
];

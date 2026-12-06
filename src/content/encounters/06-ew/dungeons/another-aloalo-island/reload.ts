import {
  type EncounterTriggers,
  actionExecutionKey,
  beforeEffectExpires,
  callout,
  isYou,
} from "$src/content/api";

import type { ActionId } from "./actions";
import type { Grouping, State, Statice } from "./state";

const source = "Statice";
const groupingMessage = { stack: "global.stackMarker", spread: "global.spread" } as const;
const marchDirection = new Map([
  ["DD2", "front"],
  ["DD3", "back"],
  ["DD4", "left"],
  ["DD5", "right"],
]);

function reloadPreviewId(action: string) {
  return `reload-preview:${action}`;
}

function loadedBullet(statice: Statice, action: string, dud: boolean) {
  const loaded = statice.bullets;
  if (loaded === null || loaded.length >= 8 || loaded.some((bullet) => bullet.action === action)) {
    return { statice, alerts: [] };
  }
  const bullets = [...loaded, { action, dud }];
  const next = { ...statice, bullets };
  if (bullets.length === 1) {
    return {
      statice: next,
      alerts: [
        callout(dud ? "global.stackThenSpread" : "global.spreadThenStack", {
          id: reloadPreviewId(action),
        }),
      ],
    };
  }
  if (bullets.length < 8) {
    const firstMiddleDud = dud && !loaded.slice(1).some((bullet) => bullet.dud);
    return {
      statice: next,
      alerts: firstMiddleDud
        ? [
            callout("safeLater", {
              id: reloadPreviewId(action),
              severity: "info",
              values: { number: loaded.length },
            }),
          ]
        : [],
    };
  }

  // The early calls assume a continuous log. Only the full pattern confirms both assignments.
  const first = bullets[0];
  if (first === undefined || first.dud === dud) {
    return { statice: next, alerts: [] };
  }
  const safe = bullets.slice(1, 7).flatMap((bullet, index) => (bullet.dud ? [index + 1] : []));
  const [chamber] = safe;
  if (chamber === undefined || safe.length !== 1) {
    return { statice: next, alerts: [] };
  }
  const trapshooting: readonly Grouping[] = first.dud ? ["stack", "spread"] : ["spread", "stack"];
  return { statice: { ...next, trapshooting, chamber }, alerts: [] };
}

export function reloadRules(idFor: ActionId): EncounterTriggers<State> {
  return [
    {
      id: "trick-reload-start",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("894A"), source },
      updateState: ({ state }) => ({
        ...state,
        statice: {
          ...state.statice,
          bullets: [],
          trapshooting: [],
          chamber: null,
          popChamber: null,
        },
      }),
    },
    {
      id: "trick-reload-bullet",
      eventKind: "ActionEffect",
      match: { abilityId: ["8925", "8926"], source },
      postRun: ({ state, event }) => {
        const outcome = loadedBullet(
          state.statice,
          actionExecutionKey(event),
          event.abilityId === "8926",
        );
        return { state: { ...state, statice: outcome.statice }, alerts: outcome.alerts };
      },
    },
    {
      id: "trick-reload-complete",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("894A"), source },
      postRun: ({ state }) => {
        const { bullets, chamber } = state.statice;
        if (bullets === null) {
          return {};
        }
        const next = { ...state, statice: { ...state.statice, bullets: null } };
        if (chamber !== null) {
          return { state: next };
        }
        const firstDud = bullets.slice(1, 7).find((bullet) => bullet.dud);
        return {
          state: next,
          retract: [bullets[0], firstDud].flatMap((bullet) =>
            bullet === undefined ? [] : [reloadPreviewId(bullet.action)],
          ),
          alerts: [callout("checkReload")],
        };
      },
    },
    {
      id: "trapshooting",
      eventKind: "StartsUsing",
      match: { abilityId: [idFor("8D1A"), idFor("8959")], source },
      postRun: ({ state }) => {
        const [first, ...trapshooting] = state.statice.trapshooting;
        return first === undefined
          ? {}
          : {
              state: { ...state, statice: { ...state.statice, trapshooting } },
              alerts: [callout(groupingMessage[first])],
            };
      },
    },
    {
      id: "trigger-happy",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("894B"), source },
      postRun: ({ state }) => {
        const number = state.statice.chamber;
        return number === null
          ? {}
          : {
              state: { ...state, statice: { ...state.statice, chamber: null } },
              alerts: [callout("number", { values: { number } })],
            };
      },
    },
    {
      id: "balloon-reminder",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("894D"), source },
      postRun: ({ state }) => {
        const number = state.statice.chamber;
        return number === null
          ? {}
          : {
              state: { ...state, statice: { ...state.statice, chamber: null, popChamber: number } },
              alerts: [callout("safeSoon", { severity: "info", values: { number } })],
            };
      },
    },
    {
      id: "pop",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("894E"), source },
      suppressMs: 20000,
      postRun: ({ state }) => {
        const number = state.statice.popChamber;
        return {
          state: { ...state, statice: { ...state.statice, popChamber: null } },
          alerts:
            number === null
              ? [callout("global.knockback")]
              : [callout("knockbackToNumber", { values: { number } })],
        };
      },
    },
    {
      id: "statice-face",
      eventKind: "GainsEffect",
      match: { effectId: ["DD2", "DD3", "DD4", "DD5"] },
      condition: isYou,
      delayMs: beforeEffectExpires(7000),
      postRun: ({ state, event }) => {
        const direction = marchDirection.get(event.effectId);
        if (direction === undefined) {
          return {};
        }
        const { chamber } = state.statice;
        if (chamber !== null) {
          return {
            state: { ...state, statice: { ...state.statice, chamber: null } },
            alerts: [
              callout("faceToNumber", { durationMs: 5000, values: { direction, number: chamber } }),
            ],
          };
        }
        const [first, ...trapshooting] = state.statice.trapshooting;
        const group = first ?? "unknown";
        return {
          state: { ...state, statice: { ...state.statice, trapshooting } },
          alerts: [callout("faceToGrouping", { durationMs: 5000, values: { direction, group } })],
        };
      },
    },
  ];
}

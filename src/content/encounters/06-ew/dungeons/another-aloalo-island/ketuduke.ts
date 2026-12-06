import {
  type EncounterTriggers,
  type RuleContext,
  actionExecutionKey,
  callout,
  hasCoordinate,
} from "$src/content/api";
import { criterionActionTable } from "$src/content/criterion-action-table";

import { actionFor } from "./actions";
import { addMember, addStatus, standardParty } from "./evidence";
import type { Buff, Crystal, Ketuduke, State } from "./state";

const source = "Ketuduke";
const crystalsMatch = { npcNameId: "12607" } as const;
const bubbleNet = { effectId: ["ECC", "E9F"] } as const;
const hydroBuff = { abilityId: ["8AB8", "8AB4"], source } as const;

function crystalAxes(crystals: readonly Crystal[]) {
  const horizontal = crystals.filter((crystal) => crystal.horizontal);
  const vertical = crystals.filter((crystal) => !crystal.horizontal);
  return horizontal.length === 2 && vertical.length === 2 ? { horizontal, vertical } : undefined;
}

function fettersWarning(ketuduke: Ketuduke, spread: boolean) {
  const axes = crystalAxes(ketuduke.crystals);
  const first = axes?.horizontal[0];
  if (axes === undefined || first === undefined) {
    return [];
  }
  const split = axes.vertical.every(({ x }) => Math.abs(x - first.x) >= 1);
  const message = split ? "fettersStackSplit" : "fettersStackColumn";
  const spreadMessage = split ? "fettersSpreadSplit" : "fettersSpreadColumn";
  return [{ messageKey: spread ? spreadMessage : message, severity: "info" as const }];
}

function hydroPosition(ketuduke: Ketuduke, world: RuleContext["world"], spread: boolean) {
  const { buff, buffPartner } = ketuduke;
  if (buff === null) {
    return [];
  }
  const grouping = spread ? "spread" : "stack";
  const sameRole =
    buffPartner !== null &&
    standardParty(world) &&
    world.player.isRole("dps") === world.actor(buffPartner.id).isRole("dps");
  const alert =
    buffPartner === null || sameRole
      ? callout("bubbleNetMech", { durationMs: 10000, values: { buff, grouping } })
      : callout("bubbleNetMechPartner", {
          durationMs: 10000,
          values: { buff, grouping, player: buffPartner.name },
        });
  const extra =
    buff === "bubble"
      ? [{ messageKey: "bubbleAnything", severity: "info" as const }]
      : fettersWarning(ketuduke, spread);
  return [alert, ...extra];
}

function bubbles(ketuduke: Ketuduke, world: RuleContext["world"]) {
  const effect = ketuduke.net.find(({ id }) => world.player.matches(id));
  if (effect === undefined) {
    return {
      ketuduke: { ...ketuduke, net: [], buff: null, buffPartner: null },
      alerts: [],
    };
  }
  const buff: Buff = effect.effectId === "ECC" ? "fetters" : "bubble";
  const partner = ketuduke.net.find(
    ({ id, effectId }) => effect.effectId === effectId && !world.player.matches(id),
  );
  const alerts =
    ketuduke.crystalRound === 1 || ketuduke.crystalRound === 4
      ? []
      : [callout("bubbleWith", { values: { buff, player: partner?.name ?? "???" } })];
  return { ketuduke: { ...ketuduke, net: [], buff, buffPartner: partner ?? null }, alerts };
}

function hydroRoleWarning(ketuduke: Ketuduke, world: RuleContext["world"]) {
  const [first, second] = ketuduke.stackTargets;
  const cleared = { ...ketuduke, stackTargets: [] };
  if (
    first === undefined ||
    second === undefined ||
    ketuduke.stackTargets.length !== 2 ||
    !standardParty(world) ||
    world.actor(first.id).isRole("dps") === world.actor(second.id).isRole("dps")
  ) {
    return { ketuduke: cleared, alerts: [] };
  }
  const grouped = ketuduke.first === "stack" ? "roleStacksThenSpread" : "roleStacks";
  const key = ketuduke.first === "spread" ? "spreadThenRoleStacks" : grouped;
  return {
    ketuduke: { ...cleared, roleStacks: true },
    alerts: [callout(key, { severity: "alarm" })],
  };
}

function nextHydroBuff(ketuduke: Ketuduke, world: RuleContext["world"], spread: boolean) {
  const hydroRound = ketuduke.hydroRound + 1;
  const double = hydroRound === 2 || hydroRound === 5;
  const grouping = spread ? "spread" : "stack";
  const next: Ketuduke = {
    ...ketuduke,
    hydroRound,
    first: double ? grouping : null,
    roleStacks: false,
    stackTargets: [],
  };
  if (double) {
    const warning = spread ? "global.spreadThenStack" : "global.stackThenSpread";
    return { ketuduke: next, alerts: [callout(warning)] };
  }
  const alerts = hydroRound === 1 || hydroRound === 6 ? hydroPosition(next, world, spread) : [];
  return { ketuduke: next, alerts };
}

export function ketudukeRules(savage: boolean): EncounterTriggers<State> {
  const idFor = actionFor(savage);
  const hydroHits = criterionActionTable(savage, [
    [["8ABA", "8ADF"], "spread"],
    [["8AB7", "8ADE"], "stack"],
  ]);
  const twintides = criterionActionTable(savage, [
    [["8ACC", "8AE7"], "in"],
    [["8ACE", "8AE9"], "out"],
  ]);
  return [
    {
      id: "spring-crystals",
      eventKind: "StartsUsing",
      match: { abilityId: "8AA8", source },
      updateState: ({ state }) => ({
        ...state,
        ketuduke: { ...state.ketuduke, crystalRound: state.ketuduke.crystalRound + 1 },
      }),
    },
    {
      id: "saturate-cleanup",
      eventKind: "StartsUsing",
      match: { abilityId: [idFor("8AAB"), idFor("8AAC")] },
      updateState: ({ state }) => ({ ...state, ketuduke: { ...state.ketuduke, crystals: [] } }),
    },
    {
      id: "spring-crystal-collect",
      eventKind: "AddedCombatant",
      match: crystalsMatch,
      updateState: ({ state, event }) => {
        const { x, y, heading, id } = event;
        if (
          !hasCoordinate(x) ||
          !hasCoordinate(y) ||
          !hasCoordinate(heading) ||
          state.ketuduke.crystals.some((crystal) => crystal.id === id)
        ) {
          return state;
        }
        const crystals = [
          ...state.ketuduke.crystals,
          { id, x, y, horizontal: Math.abs(heading) < 0.1 },
        ];
        return { ...state, ketuduke: { ...state.ketuduke, crystals } };
      },
    },
    {
      id: "spring-crystals-second",
      eventKind: "AddedCombatant",
      match: crystalsMatch,
      condition: ({ state }) =>
        state.ketuduke.crystalRound === 2 && state.ketuduke.crystals.length === 4,
      delayMs: 5000,
      postRun: ({ state }) => {
        const axes = crystalAxes(state.ketuduke.crystals);
        if (axes === undefined) {
          return {};
        }
        if (axes.vertical.some(({ y }) => Math.abs(y) > 10)) {
          return { alerts: [callout("eastWestSafe")] };
        }
        const northSouth = axes.horizontal.some(({ x }) => Math.abs(x) > 10);
        return { alerts: [callout(northSouth ? "northSouthSafe" : "cornersSafe")] };
      },
    },
    {
      id: "bubble-net-start",
      eventKind: "StartsUsing",
      match: { abilityId: ["8AAD", "8AC5"], source },
      updateState: ({ state }) => ({
        ...state,
        ketuduke: { ...state.ketuduke, net: [], buff: null, buffPartner: null },
      }),
    },
    {
      id: "bubble-net-collect",
      eventKind: "GainsEffect",
      match: bubbleNet,
      updateState: ({ state, event }) => ({
        ...state,
        ketuduke: { ...state.ketuduke, net: addStatus(state.ketuduke.net, event) },
      }),
    },
    {
      id: "foamy-fetters-bubble-weave",
      eventKind: "GainsEffect",
      match: bubbleNet,
      delayMs: ({ state }) => (state.ketuduke.net.length === 4 ? 0 : 500),
      postRun: ({ state, world }) => {
        if (state.ketuduke.net.length === 0) {
          return {};
        }
        const result = bubbles(state.ketuduke, world);
        return { state: { ...state, ketuduke: result.ketuduke }, alerts: result.alerts };
      },
    },
    {
      id: "hydro-buff",
      eventKind: "StartsUsing",
      match: hydroBuff,
      postRun: ({ state, event, world, nowMs }) => {
        const result = nextHydroBuff(state.ketuduke, world, event.abilityId === "8AB8");
        return {
          state: {
            ...state,
            ketuduke: {
              ...result.ketuduke,
              hydroCast: {
                abilityId: event.abilityId,
                expiresAtMs: nowMs + event.castTimeMs + 2500,
              },
            },
          },
          alerts: result.alerts,
        };
      },
    },
    {
      id: "hydro-buff-effect",
      eventKind: "ActionEffect",
      match: hydroBuff,
      postRun: ({ state, event, world, nowMs }) => {
        const action = actionExecutionKey(event);
        const { hydroCast, hydroEffect } = state.ketuduke;
        if (action === hydroEffect) {
          return {};
        }
        const confirmedCast =
          hydroCast?.abilityId === event.abilityId && nowMs <= hydroCast.expiresAtMs;
        const ketuduke = {
          ...state.ketuduke,
          hydroCast: null,
          hydroEffect: action,
        };
        if (confirmedCast) {
          return { state: { ...state, ketuduke } };
        }
        const result = nextHydroBuff(ketuduke, world, event.abilityId === "8AB8");
        return { state: { ...state, ketuduke: result.ketuduke }, alerts: result.alerts };
      },
    },
    {
      id: "hydro-double-second-buff",
      eventKind: "ActionEffect",
      match: { abilityId: ["8C6D", "8AB5"], source },
      updateState: ({ state, event }) => {
        let { hydroRound } = state.ketuduke;
        // Only rounds two and five have a second buff. It can confirm either round without its primary buff.
        if (hydroRound === 1 || hydroRound === 4) {
          hydroRound += 1;
        }
        return {
          ...state,
          ketuduke: {
            ...state.ketuduke,
            hydroRound,
            first: event.abilityId === "8AB5" ? "spread" : "stack",
          },
        };
      },
    },
    {
      id: "hydro-double-followup",
      eventKind: "ActionEffect",
      match: { abilityId: hydroHits.keys, source },
      condition: ({ event, state }) => state.ketuduke.first === hydroHits.get(event.abilityId),
      suppressMs: 10000,
      postRun: ({ state }) => {
        const { first, roleStacks } = state.ketuduke;
        const grouping = roleStacks ? "roleStacks" : "global.stackMarker";
        return {
          alerts: [callout(first === "stack" ? "global.spread" : grouping, { severity: "info" })],
        };
      },
    },
    {
      id: "hydrofall-stack-collect",
      eventKind: "GainsEffect",
      match: { effectId: "EA3" },
      updateState: ({ state, event }) => ({
        ...state,
        ketuduke: {
          ...state.ketuduke,
          stackTargets: addMember(state.ketuduke.stackTargets, event.targetId, event.target),
        },
      }),
    },
    {
      id: "hydrofall-role-stack",
      eventKind: "GainsEffect",
      match: { effectId: "EA3" },
      delayMs: ({ state }) => (state.ketuduke.stackTargets.length === 2 ? 0 : 500),
      postRun: ({ state, world }) => {
        if (state.ketuduke.stackTargets.length === 0) {
          return {};
        }
        const result = hydroRoleWarning(state.ketuduke, world);
        return { state: { ...state, ketuduke: result.ketuduke }, alerts: result.alerts };
      },
    },
    {
      id: "twintides",
      eventKind: "StartsUsing",
      match: { abilityId: twintides.keys, source },
      postRun: ({ state, event }) => {
        const twintide = twintides.get(event.abilityId);
        if (twintide === undefined) {
          return {};
        }
        const first = twintide === "in" ? "out" : "in";
        const group = state.ketuduke.roleStacks ? "roles" : "stack";
        return {
          state: { ...state, ketuduke: { ...state.ketuduke, twintide } },
          alerts: [callout("twintides", { values: { first, second: twintide, group } })],
        };
      },
    },
    {
      id: "twintides-followup",
      eventKind: "ActionEffect",
      match: { abilityId: idFor("8ABC"), source },
      suppressMs: 5000,
      postRun: ({ state }) => {
        const range = state.ketuduke.twintide;
        const group = state.ketuduke.roleStacks ? "roles" : "stack";
        return range === null
          ? {}
          : {
              state: { ...state, ketuduke: { ...state.ketuduke, twintide: null } },
              alerts: [
                callout("twintidesFollowup", { severity: "info", values: { range, group } }),
              ],
            };
      },
    },
    {
      id: "angry-seas",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8AC1"), source },
      postRun: ({ state }) => {
        if (state.ketuduke.first === null) {
          return { alerts: [callout("global.knockback")] };
        }
        const grouping = state.ketuduke.roleStacks ? "roles" : "stack";
        const group = state.ketuduke.first === "spread" ? "spread" : grouping;
        return { alerts: [callout("angrySeas", { values: { group } })] };
      },
    },
  ];
}

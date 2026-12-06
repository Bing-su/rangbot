import {
  type EncounterTrigger,
  type EncounterTriggers,
  actionExecutionKey,
  beforeCastEnds,
  callout,
  isYou,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";

import { type Group, type State, source } from "./state";

const capes = matchTable("abilityId", [
  ["69FD", "northCape"],
  ["69FF", "eastCape"],
  ["69FE", "southCape"],
  ["6A00", "westCape"],
]);
const acting = new Map([
  ["B6D", "dps"],
  ["B6E", "healer"],
  ["B6F", "tank"],
]);
const wells = ["69D7", "69D6"] as const;

function group(role: string | undefined): Group | null {
  switch (role) {
    case "tank":
    case "healer":
      return "supports";
    case "dps":
      return "dps";
    case undefined:
    default:
      return null;
  }
}

function other(role: Group): Group {
  return role === "dps" ? "supports" : "dps";
}

function roles(key: string, role: Group | null, severity: "info" | "alert" = "info") {
  return callout(key, { severity, values: { role: role ?? "unknownRole" } });
}

const well = {
  id: "well-pinax-knockback",
  eventKind: "StartsUsing",
  match: { abilityId: "69D6", source },
  capture: ({ state }) => ({ followedByShift: state.pinaxCount % 2 === 0 }),
  delayMs: ({ capture, event }) =>
    Math.max(0, event.castTimeMs - (capture.followedByShift ? 2400 : 5000)),
  postRun: ({ capture }) => ({
    alerts: [
      capture.followedByShift
        ? callout("global.knockback", { durationMs: 2400 })
        : callout("middleKnockback", { severity: "info", durationMs: 5000 }),
    ],
  }),
} satisfies EncounterTrigger<State, { followedByShift: boolean }>;

export const pinaxTriggers = [
  onCast("decollation", { abilityId: "6A09", source }, responses.aoe()),
  {
    id: "bloodrake",
    eventKind: "StartsUsing",
    match: { abilityId: "69D8", source },
    updateState: ({ state, event, nowMs }) => {
      const bloodrakes = state.bloodrakes + 1;
      return {
        ...state,
        bloodrakes,
        secondBloodrakeEndsAt:
          bloodrakes === 2 ? nowMs + event.castTimeMs : state.secondBloodrakeEndsAt,
      };
    },
    response: responses.aoe(),
  },
  {
    id: "bloodrake-role",
    eventKind: "ActionEffect",
    match: { abilityId: "69D8", source },
    condition: ({ state }) => state.bloodrakes === 1 || state.bloodrakes === 2,
    postRun: ({ state, event, world, nowMs }) => {
      const execution = actionExecutionKey(event);
      const { tethers, debuffs } = state.bloodrakeActions;
      // The first impact can arrive during the second cast, before that cast can deal damage.
      const earlierExecution =
        debuffs === undefined
          ? state.secondBloodrakeEndsAt !== null && nowMs < state.secondBloodrakeEndsAt
          : debuffs.execution !== execution;
      const round =
        state.bloodrakes === 1 ||
        tethers?.execution === execution ||
        (tethers === undefined && earlierExecution)
          ? "tethers"
          : "debuffs";
      const previous = state.bloodrakeActions[round];
      if (previous !== undefined && (previous.execution !== execution || previous.resolved)) {
        return {};
      }
      const marked = world.player.matches(event.targetId)
        ? world.player.role()
        : world.actor(event.targetId).role();
      const role = group(marked);
      const next = {
        ...state,
        // Later rows can supply role evidence after the next cast starts.
        bloodrakeActions: {
          ...state.bloodrakeActions,
          [round]: { execution, resolved: role !== null },
        },
      };
      if (role === null) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const assigned = other(role);
      if (round === "tethers") {
        return {
          state: { ...next, tetherRole: assigned },
          alerts: [
            roles(state.debuffRole === assigned ? "roleEverything" : "roleTethers", assigned),
          ],
        };
      }
      return {
        state: { ...next, debuffRole: assigned },
        alerts: [roles(state.tetherRole === assigned ? "roleEverything" : "roleDebuffs", assigned)],
      };
    },
  },
  {
    id: "belone-coils",
    eventKind: "StartsUsing",
    match: { abilityId: ["69DE", "69DF", "69E0", "69E1"], source },
    suppressMs: 1000,
    postRun: ({ state, event, world }) => {
      const tower = event.abilityId === "69DE" ? "dps" : "supports";
      const assignment = other(tower);
      const mine = group(world.player.role());
      if (!state.beloneCoilsTwo) {
        return {
          state: {
            ...state,
            beloneCoilsTwo: true,
            tetherRole: assignment,
            debuffRole: null,
            hasRoleCall: false,
            ignoreChlamys: true,
          },
          alerts: [
            mine === assignment
              ? roles("roleTethers", assignment, "alert")
              : roles("roleTowers", tower, "alert"),
          ],
        };
      }
      const key = state.tetherRole === assignment ? "roleEverything" : "roleDebuffs";
      return {
        state: { ...state, debuffRole: assignment, ignoreChlamys: false },
        alerts: [
          mine === assignment ? roles(key, assignment) : roles("roleTowers", tower, "alert"),
        ],
      };
    },
  },
  {
    id: "role-call",
    eventKind: "GainsEffect",
    match: { effectId: ["AF2", "AF3"] },
    condition: isYou,
    postRun: ({ state, event, world }) => {
      const granted = event.effectId === "AF2";
      const correctRole =
        state.debuffRole !== null && group(world.player.role()) === state.debuffRole;
      return {
        state: { ...state, hasRoleCall: granted && correctRole },
        alerts: granted && !correctRole ? [callout("passRoleCall", { severity: "info" })] : [],
      };
    },
  },
  {
    id: "directors-belone",
    eventKind: "ActionEffect",
    match: { abilityId: "69E6", source },
    delayMs: 1400,
    suppressMs: 1000,
    postRun: ({ world, state }) =>
      !state.hasRoleCall &&
      state.debuffRole !== null &&
      group(world.player.role()) === state.debuffRole
        ? { alerts: [callout("getRoleCall")] }
        : {},
  },
  {
    id: "inversive-chlamys",
    eventKind: "StartsUsing",
    match: { abilityId: "69ED", source },
    condition: ({ state }) => !state.ignoreChlamys,
    postRun: ({ state }) => ({
      alerts: [roles("roleTethers", state.tetherRole, "alert")],
      state: state.beloneCoilsTwo ? state : { ...state, tetherRole: null, hasRoleCall: false },
    }),
  },
  onCast(
    "elegant-evisceration",
    { abilityId: "6A08", source },
    responses.tankBusterSwap({ swapWithoutTarget: true }),
  ),
  {
    id: "pinax-start",
    eventKind: "StartsUsing",
    match: { abilityId: "69CF", source },
    updateState: ({ state }) => ({ ...state, pinaxCount: 0, wellShiftKnockback: false }),
  },
  {
    id: "pinax-well-levinstrike",
    eventKind: "StartsUsing",
    match: { abilityId: wells, source },
    postRun: ({ state, event }) => {
      const pinaxCount = state.pinaxCount + 1;
      const isWell = event.abilityId === "69D6";
      const followedByShift = isWell && pinaxCount % 2 === 0;
      return {
        state: {
          ...state,
          pinaxCount,
          wellShiftKnockback: state.wellShiftKnockback || followedByShift,
        },
        alerts: [
          isWell
            ? callout(followedByShift ? "wellShift" : "well", { severity: "info" })
            : callout("thunder", { severity: "alarm", durationMs: 6000 }),
        ],
      };
    },
  },
  well,
  onCast("acid-pinax", { abilityId: "69D4", source }, responses.spread({ severity: "alert" })),
  onCast(
    "lava-pinax",
    { abilityId: "69D5", source },
    callout("global.healerGroups", { severity: "info" }),
  ),
  ...(
    [
      ["6A02", "northCleave"],
      ["6A04", "eastCleave"],
      ["6A03", "southCleave"],
      ["6A05", "westCleave"],
    ] as const
  ).map(([abilityId, key]) => onCast(key, { abilityId, source }, callout(key))),
  {
    id: "directional-shift-cape",
    eventKind: "StartsUsing",
    match: { abilityId: capes.keys, source },
    postRun: ({ event }) => {
      const key = capes.get(event.abilityId);
      return key === undefined ? {} : { alerts: [callout(key, { severity: "info" })] };
    },
  },
  {
    id: "directional-shift-knockback",
    eventKind: "StartsUsing",
    match: { abilityId: capes.keys, source },
    condition: ({ state }) => !state.wellShiftKnockback,
    delayMs: beforeCastEnds(5000),
    response: responses.knockback(),
  },
  {
    id: "clear-shift-knockback",
    eventKind: "StartsUsing",
    match: { abilityId: capes.keys, source },
    updateState: ({ state }) => ({ ...state, wellShiftKnockback: false }),
  },
  {
    id: "acting-role",
    eventKind: "GainsEffect",
    match: { effectId: ["B6D", "B6E", "B6F"] },
    condition: isYou,
    postRun: ({ event }) => {
      const actingRole = acting.get(event.effectId) ?? "unknownRole";
      return { alerts: [callout("acting", { severity: "info", values: { actingRole } })] };
    },
  },
  onCast(
    "belone-bursts",
    { abilityId: "69D9", source },
    callout("beloneBursts", { severity: "info" }),
  ),
  ...(
    [
      ["69F5", "acidTile"],
      ["69F6", "lavaTile"],
      ["69F7", "wellTile"],
      ["69F8", "thunderTile"],
    ] as const
  ).map(([abilityId, pinax]) => ({
    id: pinax,
    eventKind: "StartsUsing" as const,
    match: { abilityId, source },
    postRun: () => ({ alerts: [callout("priSafe", { values: { pinax } })] }),
  })),
] satisfies EncounterTriggers<State>;

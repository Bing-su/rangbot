import {
  type EncounterTriggers,
  type RuleContext,
  actionExecutionKey,
  callout,
  onCast,
  responses,
} from "$src/content/api";

import { alignmentTriggers } from "./alignment";
import { conceptTriggers } from "./concepts";
import { type NamedTarget, type State, initialState, source } from "./state";

const dominionHit = { abilityId: "79DB", source };
const tyrantsFire = { abilityId: "75F0", source };

function towerPartners(context: RuleContext<"ActionEffect", State>, hit: boolean) {
  const { state, world } = context;
  const hitTargets = state.deformation;
  if (hit) {
    return hitTargets.filter(({ id }) => !world.player.matches(id));
  }
  const roster = world.partyRoster()?.event.party.filter(({ inParty }) => inParty);
  if (roster?.length !== 8 || hitTargets.length !== 4) {
    return [];
  }
  const hitIds = new Set(hitTargets.map(({ id }) => id));
  return roster.flatMap(({ id, name }) =>
    name === null || world.player.matches(id) || hitIds.has(id) ? [] : [{ id, name }],
  );
}

function towerReminder(context: RuleContext<"ActionEffect", State>, hit: boolean) {
  const { world } = context;
  const wave = hit ? "second" : "first";
  const severity = hit ? "info" : "alert";
  const durationMs = hit ? 10000 : 5000;
  const possible = towerPartners(context, hit);
  const role = world.player.role();
  const partners =
    role === undefined
      ? []
      : possible.filter(({ id }) => {
          const other = world.actor(id).role();
          return other !== undefined && (other === "dps") === (role === "dps");
        });
  const [partner] = partners;
  if (partners.length === 1 && partner !== undefined) {
    return callout(`tower.${wave}-partner`, {
      severity,
      durationMs,
      values: { player: partner.name },
    });
  }
  const [p1, p2, p3] = possible;
  if (p1 !== undefined && p2 !== undefined && p3 !== undefined) {
    return callout(`tower.${wave}-multiple`, {
      severity,
      durationMs,
      values: { player1: p1.name, player2: p2.name, player3: p3.name },
    });
  }
  return callout(`tower.${wave}-unknown`, { severity, durationMs });
}

export const finalTriggers: EncounterTriggers<State> = [
  {
    id: "final-cast",
    eventKind: "StartsUsing",
    match: { abilityId: ["79DF", "79AC", "75ED", "79D9"], source },
    condition: ({ state }) => !state.final,
    updateState: () => ({ ...initialState(), final: true }),
  },
  {
    id: "final-recovery",
    eventKind: "ActionEffect",
    match: { abilityId: ["72C2", "75ED"], source },
    condition: ({ state }) => !state.final,
    updateState: () => ({ ...initialState(), final: true }),
  },
  onCast(
    "aioniopyr",
    { abilityId: "79DF", source },
    callout("global.bleedAoe", { severity: "info" }),
  ),
  onCast("unholy-darkness", { abilityId: "79DD", source }, callout("splitBusters")),
  ...alignmentTriggers,
  ...conceptTriggers,
  {
    id: "limitless-desolation",
    eventKind: "StartsUsing",
    match: { abilityId: "75ED", source },
    updateState: ({ state }) => ({ ...state, fireExecutions: [], tower: null, flare: 0 }),
    response: responses.spread({ severity: "alert" }),
  },
  {
    id: "tyrant-fire-wave",
    eventKind: "ActionExecution",
    match: tyrantsFire,
    postRun: ({ state, event }) => {
      const fireExecutions = [...state.fireExecutions, actionExecutionKey(event)];
      return {
        state: { ...state, fireExecutions },
        alerts: [
          callout("number", {
            severity: "info",
            durationMs: 2000,
            speechKey: undefined,
            values: { num: fireExecutions.length },
          }),
        ],
      };
    },
  },
  {
    id: "tyrant-fire-personal",
    eventKind: "ActionEffect",
    match: tyrantsFire,
    condition: ({ event, world }) => world.player.matches(event.targetId),
    suppressMs: 1000,
    postRun: ({ state, event }) => {
      const num = state.fireExecutions.indexOf(actionExecutionKey(event)) + 1;
      return num === 0
        ? {}
        : {
            state: { ...state, tower: num },
            alerts: [callout("number", { durationMs: 7900, values: { num } })],
          };
    },
  },
  {
    id: "tyrant-flare-towers",
    eventKind: "StartsUsing",
    match: { abilityId: "7A88", source },
    suppressMs: 1000,
    postRun: ({ state }) => {
      const num = state.flare + 1;
      return {
        state: { ...state, flare: num },
        alerts: state.tower === num ? [callout("soakTower", { values: { num } })] : [],
      };
    },
  },
  {
    id: "dominion",
    eventKind: "StartsUsing",
    match: { abilityId: "79D9", source },
    updateState: ({ state }) => ({ ...state, deformation: [], dominion: true }),
    response: responses.spread({ severity: "alert" }),
  },
  {
    id: "deformation-collect",
    eventKind: "ActionEffect",
    match: dominionHit,
    condition: ({ state, event }) =>
      state.dominion && !state.deformation.some(({ id }) => id === event.targetId),
    updateState: ({ state, event }) => {
      const target: NamedTarget = { id: event.targetId, name: event.target };
      return { ...state, deformation: [...state.deformation, target] };
    },
  },
  {
    id: "deformation-waves",
    eventKind: "ActionEffect",
    match: dominionHit,
    condition: ({ state }) => state.dominion,
    delayMs: 500,
    suppressMs: 1000,
    postRun: (context) => {
      const { state, world } = context;
      const hit = state.deformation.some(({ id }) => world.player.matches(id));
      return {
        state: { ...state, dominion: false },
        alerts: hit || state.deformation.length === 4 ? [towerReminder(context, hit)] : [],
      };
    },
  },
  onCast("aionagonia", { abilityId: "7A22", source }, callout("bigBleed")),
];

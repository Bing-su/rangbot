import {
  type EncounterTriggers,
  actionExecutionKey,
  callout,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

import { footfallsTriggers } from "./footfalls";
import { locationTriggers } from "./locations";
import { snakeTriggers } from "./snakes";
import { type State, source } from "./state";

const flare = { abilityId: "72CE", source };
const uplift = { abilityId: "7935", source };

export const doorTriggers: EncounterTriggers<State> = [
  onCast("genesis", { abilityId: "7944", source }, responses.aoe()),
  {
    id: "scorching-fang-suns-pinion",
    eventKind: "StartsUsing",
    match: { abilityId: ["7912", "7913"], source },
    instance: (event) => event.abilityId,
    suppressMs: 1000,
    postRun: ({ state, event }) => {
      const direction = event.abilityId === "7912" ? "out" : "in";
      return {
        state: { ...state, conceptual: null },
        alerts: [
          callout(
            state.conceptual === null
              ? `move.${direction}`
              : `move.${direction}-${state.conceptual}`,
          ),
        ],
      };
    },
  },
  onCast(
    "flameviper",
    { abilityId: "7945", source },
    responses.tankBusterSwap({ swapWithoutTarget: true }),
  ),
  {
    id: "conceptual-flare",
    eventKind: "StartsUsing",
    match: { abilityId: ["7914", "7915"], source },
    postRun: ({ state, event }) => {
      const conceptual = event.abilityId === "7914" ? "spread" : "stacks";
      return {
        state: { ...state, conceptual },
        alerts: [callout(`conceptual.${conceptual}`, { severity: "info" })],
      };
    },
  },
  onCast("octaflare", { abilityId: "791D", source }, responses.spread({ severity: "alarm" })),
  {
    id: "tetraflare-flamevipers",
    eventKind: "StartsUsing",
    match: { abilityId: ["791E", "791F"], source },
    postRun: ({ state, event }) => {
      const receiver = event.abilityId === "791E" ? "stacks" : "protean";
      const { clone } = state;
      const direction = clone === "bird" ? "in" : "out";
      return {
        state: { ...state, clone: null },
        alerts: [callout(clone === null ? `move.${receiver}` : `move.${direction}-${receiver}`)],
      };
    },
  },
  ...locationTriggers,
  onCast("ektothermos", { abilityId: "79EA", source }, responses.aoe()),
  {
    id: "footprint",
    eventKind: "ActionEffect",
    match: { abilityId: "794B", source },
    delayMs: 1500,
    suppressMs: 1000,
    response: responses.knockback(),
  },
  onCast("snaking-kick", { abilityId: "794C", source }, callout("global.getOut")),
  ...snakeTriggers,
  {
    id: "uplift-count",
    eventKind: "ActionExecution",
    match: uplift,
    postRun: ({ state, event }) => {
      const upliftExecutions = [...state.upliftExecutions, actionExecutionKey(event)];
      return {
        state: { ...state, upliftExecutions },
        alerts: [
          callout("number", {
            severity: "info",
            speechKey: undefined,
            durationMs: 1700,
            values: { num: upliftExecutions.length },
          }),
        ],
      };
    },
  },
  {
    id: "uplift-personal",
    eventKind: "ActionEffect",
    match: uplift,
    condition: isYou,
    suppressMs: 1000,
    postRun: ({ state, event }) => {
      const num = state.upliftExecutions.indexOf(actionExecutionKey(event)) + 1;
      return num === 0
        ? {}
        : { alerts: [callout("number", { durationMs: 13300, values: { num } })] };
    },
  },
  ...footfallsTriggers,
  {
    id: "seen-flare-clone",
    eventKind: "StartsUsing",
    match: { abilityId: ["7952", "7953"] },
    condition: ({ state }) => state.flareTargets.length > 0,
    instance: (event) => event.abilityId,
    suppressMs: 1000,
    updateState: ({ state, event }) => ({
      ...state,
      clone: event.abilityId === "7953" ? "bird" : "snake",
    }),
  },
  {
    id: "hemitheos-flare-hit",
    eventKind: "ActionEffect",
    match: flare,
    condition: ({ state, event }) => !state.flareTargets.includes(event.targetId),
    postRun: ({ state, event, world }) => ({
      state: { ...state, flareTargets: [...state.flareTargets, event.targetId] },
      alerts: world.player.matches(event.targetId) ? [callout("flareAvoidProtean")] : [],
    }),
  },
  {
    id: "hemitheos-flare-not-hit",
    eventKind: "ActionEffect",
    match: flare,
    delayMs: 500,
    suppressMs: 1000,
    postRun: ({ state, world }) => ({
      alerts: !state.flareTargets.some((id) => world.player.matches(id))
        ? [callout("flareInProtean", { severity: "info" })]
        : [],
    }),
  },
  {
    id: "snake-two-clones",
    eventKind: "StartsUsing",
    match: { abilityId: "7931", source },
    updateState: ({ state }) => ({ ...state, gorgospit: true }),
  },
];

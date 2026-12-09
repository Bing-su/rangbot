import {
  type EncounterTrigger,
  type RuleContext,
  beforeEffectExpires,
  callout,
  isYou,
  memoryNpcId,
  memoryNumber,
} from "$src/content/api";
import type { PositionOutcome } from "$src/engine/input/position-query";

import {
  type MeteorElement,
  type MeteorPattern,
  avoidEarthDirection,
  observeMeteor,
} from "./meteor-model";
import { completeParty } from "./party";
import type { Triggers } from "./settings";
import type { State } from "./state";

const elements = new Map<string, MeteorElement>([
  ["1EBF25", "wind"],
  ["1EBF26", "dark"],
  ["1EBF27", "earth"],
  ["1EBF28", "fire"],
]);

export function meteorTowerAssignment(
  state: State,
  world: RuleContext["world"],
): "FireEarth" | "Holy" | undefined {
  if (state.meteor.lightResistanceDown) {
    return "FireEarth";
  }
  const party = completeParty(world);
  const hits = Object.keys(state.meteor.lightPlayers);
  // Four distinct marked party members close this mechanic's assignment set; a missing self log alone cannot.
  if (
    party?.length === 8 &&
    hits.length === 4 &&
    hits.every((id) => party.includes(id)) &&
    party.some((id) => world.player.matches(id))
  ) {
    return "Holy";
  }
  return undefined;
}

function requestSelf({ world }: Pick<RuleContext, "world">) {
  return world.player.id === undefined
    ? undefined
    : { actorIds: [world.player.id], maxAgeMs: 100, timeoutMs: 1000 };
}

function direction({
  query,
  world,
  state,
}: {
  query?: PositionOutcome;
  world: RuleContext["world"];
  state: { meteor: { pattern: MeteorPattern | null } };
}) {
  const point =
    query?.kind === "positions" && query.positions.length === 1
      ? query.positions.find((sample) => world.player.matches(sample.actorId))
      : undefined;
  if (state.meteor.pattern === null || point === undefined) {
    return undefined;
  }
  return avoidEarthDirection(state.meteor.pattern, point.x);
}

type GuidanceCapture = { id: string; expiresAtMs: number };
const doomCollectionDelayMs = 100;
const doomDisplayDurationMs = 3000;

function earthAvoidance(context: {
  query?: PositionOutcome;
  state: { meteor: { pattern: MeteorPattern | null } };
  world: RuleContext["world"];
  capture: GuidanceCapture;
  successDurationMs: number;
}) {
  const move = direction(context);
  const timing =
    move === undefined
      ? context.capture
      : { id: context.capture.id, durationMs: context.successDurationMs };
  const options = { ...timing, severity: "info" } as const;
  return {
    alerts: [
      move === undefined
        ? callout("meteorAvoidEarthPending", options)
        : callout("meteorAvoidEarth", { ...options, values: { direction: move } }),
    ],
  };
}

const stoneThree = {
  id: "stone-three",
  eventKind: "StartsUsing",
  match: { abilityId: "B4F7", source: "Lindwurm" },
  condition: ({ state, world }) => !state.meteor.pyretic && !world.player.hasCapability("cleanse"),
  suppressMs: 1000,
  capture: ({ nowMs, event }) => ({
    id: `stone-three:${nowMs}`,
    expiresAtMs: nowMs + event.castTimeMs,
  }),
  request: (context) => {
    if (context.state.meteor.pattern === null) {
      return undefined;
    }
    const request = requestSelf(context);
    const remainingMs = context.capture.expiresAtMs - context.nowMs;
    return request === undefined || remainingMs <= 0
      ? undefined
      : { ...request, timeoutMs: Math.min(request.timeoutMs, remainingMs) };
  },
  postRun: (context) => earthAvoidance({ ...context, successDurationMs: context.event.castTimeMs }),
} satisfies EncounterTrigger<State, GuidanceCapture>;

const missingDooms = {
  id: "missing-dooms",
  eventKind: "ActionEffect",
  match: { abilityId: "B4F6" },
  condition: ({ world }) => world.player.hasCapability("cleanse"),
  suppressMs: 9999000,
  delayMs: 500,
  guard: ({ state }) => Object.keys(state.meteor.dooms).length === 0 && !state.meteor.pyretic,
  capture: ({ nowMs }) => ({ id: `missing-dooms:${nowMs}`, expiresAtMs: nowMs + 3500 }),
  request: (context) => (context.state.meteor.pattern === null ? undefined : requestSelf(context)),
  postRun: (context) => earthAvoidance({ ...context, successDurationMs: doomDisplayDurationMs }),
} satisfies EncounterTrigger<State, GuidanceCapture>;

const doomCleanse = {
  id: "doom-cleanse",
  eventKind: "GainsEffect",
  match: { effectId: "D24" },
  condition: ({ world }) => world.player.hasCapability("cleanse"),
  suppressMs: 1000,
  delayMs: doomCollectionDelayMs,
  task: { key: () => "doom-window", policy: "keepPending" },
  capture: ({ nowMs }) => ({
    id: `doom-cleanse:${nowMs}`,
    expiresAtMs: nowMs + doomCollectionDelayMs + doomDisplayDurationMs,
  }),
  request: (context) =>
    context.state.meteor.pyretic || context.state.meteor.pattern === null
      ? undefined
      : requestSelf(context),
  postRun: (context) => {
    const players = Object.values(context.state.meteor.dooms);
    if (players.length === 0) {
      return { diagnostic: "insufficientEvidence" as const };
    }
    let count = "One";
    if (players.length === 2) {
      count = "Two";
    } else if (players.length > 2) {
      count = "Many";
    }
    const move = direction(context);
    let avoidance = move === undefined ? "AvoidPending" : "Avoid";
    if (context.state.meteor.pyretic) {
      avoidance = "";
    }
    const timing =
      avoidance === "Avoid"
        ? { id: context.capture.id, durationMs: doomDisplayDurationMs }
        : context.capture;
    const messageKey = `meteorCleanse${count}${avoidance}`;
    return {
      alerts: [
        callout(messageKey, {
          ...timing,
          severity: "info",
          ...(count === "Two" && { speechKey: `${messageKey}Speech` }),
          values: {
            target1: players[0] ?? "",
            target2: players[1] ?? "",
            ...(move !== undefined && !context.state.meteor.pyretic && { direction: move }),
          },
        }),
      ],
    };
  },
} satisfies EncounterTrigger<State, GuidanceCapture>;

export const meteorTriggers = [
  {
    id: "meteor-pattern",
    eventKind: "CombatantMemory",
    match: { change: "Add" },
    updateState: ({ event, state }) => {
      const npc = memoryNpcId(event);
      const kind = npc === undefined ? undefined : elements.get(npc);
      const x = memoryNumber(event, "PosX");
      return kind === undefined || x === undefined
        ? state
        : { ...state, meteor: observeMeteor(state.meteor, kind, x) };
    },
  },
  {
    id: "meteor-status",
    eventKind: "GainsEffect",
    match: { effectId: ["12A0", "1044", "D24"] },
    updateState: ({ event, state, world }) => {
      const id = world.actor(event.targetId).id;
      if (event.effectId === "D24") {
        return id === undefined
          ? state
          : {
              ...state,
              meteor: { ...state.meteor, dooms: { ...state.meteor.dooms, [id]: event.target } },
            };
      }
      if (event.effectId === "1044" && id !== undefined) {
        return {
          ...state,
          meteor: {
            ...state.meteor,
            lightPlayers: { ...state.meteor.lightPlayers, [id]: true },
            lightResistanceDown:
              state.meteor.lightResistanceDown || world.player.matches(event.targetId),
          },
        };
      }
      if (!world.player.matches(event.targetId)) {
        return state;
      }
      return {
        ...state,
        meteor: {
          ...state.meteor,
          ...(event.effectId === "12A0" ? { pyretic: true } : { lightResistanceDown: true }),
        },
      };
    },
  },
  {
    id: "personal-light-tower-guidance",
    eventKind: "GainsEffect",
    match: { effectId: "1044" },
    condition: ({ state, event, world }) =>
      state.idyllic.vision === 3 && world.player.matches(event.targetId),
    postRun: () => ({
      alerts: [callout("idyllicFireEarthTowerLater", { severity: "info" })],
    }),
  },
  {
    id: "light-tower-guidance",
    eventKind: "GainsEffect",
    match: { effectId: "1044" },
    condition: ({ state }) => state.idyllic.vision === 3,
    delayMs: 100,
    task: { key: () => "light-window", policy: "keepPending" },
    initialLocalState: () => ({ announced: 0 }),
    postRun: ({ state, world, localState }) => {
      if (state.meteor.lightResistanceDown || localState.announced === 1) {
        return undefined;
      }
      const assignment = meteorTowerAssignment(state, world);
      return assignment === undefined
        ? { diagnostic: "insufficientEvidence" }
        : {
            localState: { announced: 1 },
            alerts: [callout(`idyllic${assignment}TowerLater`, { severity: "info" })],
          };
    },
  },
  stoneThree,
  doomCleanse,
  missingDooms,
  {
    id: "portent-self",
    eventKind: "GainsEffect",
    match: { effectId: ["129E", "129F"] },
    condition: isYou,
    delayMs: beforeEffectExpires(5300),
    postRun: ({ event, context }) => ({
      alerts: [
        callout(
          `portent${event.effectId === "129E" ? "Wind" : "Dark"}${context.options.portentStrategy}`,
          { severity: "info" },
        ),
      ],
    }),
  },
  {
    id: "portent-baits",
    eventKind: "GainsEffect",
    match: { effectId: ["129E", "129F"] },
    condition: ({ state }) => state.meteor.lightResistanceDown,
    suppressMs: 1000,
    delayMs: beforeEffectExpires(5300),
    postRun: ({ state, context }) => ({
      alerts: [
        callout(
          `portent${state.meteor.pyretic ? "Fire" : "Earth"}${context.options.portentStrategy}`,
          { severity: "info" },
        ),
      ],
    }),
  },
] satisfies Triggers;

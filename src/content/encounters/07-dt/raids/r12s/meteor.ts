import {
  type EncounterTrigger,
  type EncounterTriggers,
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
import { readR12sOptions } from "./settings";
import type { State } from "./state";

const elements: Readonly<Record<string, MeteorElement>> = {
  "1EBF25": "wind",
  "1EBF26": "dark",
  "1EBF27": "earth",
  "1EBF28": "fire",
};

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
  return avoidEarthDirection(state.meteor.pattern, point?.x);
}

type GuidanceCapture = { outputId: string; expiresAtMs: number };
function refineEarth(context: {
  query?: PositionOutcome;
  state: { meteor: { pattern: MeteorPattern | null } };
  world: RuleContext["world"];
  capture: GuidanceCapture;
}) {
  if (context.query?.kind !== "positions" || context.state.meteor.pattern === null) {
    return undefined;
  }
  const move = direction(context);
  return {
    alerts: [
      callout("meteorAvoidEarth", {
        id: context.capture.outputId,
        expiresAtMs: context.capture.expiresAtMs,
        severity: "info",
        values: { direction: move },
      }),
      callout(`meteorDirection.${move}`, {
        display: false,
        severity: "info",
        expiresAtMs: context.capture.expiresAtMs,
      }),
    ],
  };
}
const stoneThreeEarly = {
  id: "stone-three-early",
  eventKind: "StartsUsing",
  match: { abilityId: "B4F7", source: "Lindwurm" },
  condition: ({ state, world }) => !state.meteor.pyretic && !world.player.hasCapability("cleanse"),
  suppressMs: 1000,
  capture: ({ nowMs, event }) => ({
    outputId: `stone-three:${nowMs}`,
    expiresAtMs: nowMs + event.castTimeMs,
  }),
  postRun: ({ capture }: { capture: GuidanceCapture }) => ({
    alerts: [
      callout("meteorAvoidEarthPending", {
        id: capture.outputId,
        expiresAtMs: capture.expiresAtMs,
        severity: "info",
      }),
    ],
  }),
} satisfies EncounterTrigger<State, GuidanceCapture>;

const stoneThreeDirection = {
  ...stoneThreeEarly,
  id: "stone-three",
  eventKind: "StartsUsing",
  request: (context) => {
    const request = requestSelf(context);
    const remainingMs = context.capture.expiresAtMs - context.nowMs;
    return request === undefined || remainingMs <= 0
      ? undefined
      : { ...request, timeoutMs: Math.min(request.timeoutMs, remainingMs) };
  },
  postRun: refineEarth,
} satisfies EncounterTrigger<State, GuidanceCapture>;

const missingDoomsEarly = {
  ...stoneThreeEarly,
  id: "missing-dooms-early",
  eventKind: "ActionEffect",
  match: { abilityId: "B4F6" },
  condition: ({ world }) => world.player.hasCapability("cleanse"),
  suppressMs: 9999000,
  delayMs: 500,
  guard: ({ state }) => Object.keys(state.meteor.dooms).length === 0 && !state.meteor.pyretic,
  capture: ({ nowMs }) => ({ outputId: `missing-dooms:${nowMs}`, expiresAtMs: nowMs + 3500 }),
} satisfies EncounterTrigger<State, GuidanceCapture>;

const missingDoomsDirection = {
  ...missingDoomsEarly,
  id: "missing-dooms",
  eventKind: "ActionEffect",
  request: requestSelf,
  postRun: refineEarth,
} satisfies EncounterTrigger<State, GuidanceCapture>;

const doomEarly = {
  id: "doom-cleanse-early",
  eventKind: "GainsEffect",
  match: { effectId: "D24" },
  condition: ({ world }) => world.player.hasCapability("cleanse"),
  suppressMs: 1000,
  delayMs: 100,
  task: { key: () => "doom-window", policy: "once" },
  capture: ({ nowMs }) => ({ outputId: `doom-cleanse:${nowMs}`, expiresAtMs: nowMs + 3100 }),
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
    let avoidance = context.query?.kind === "positions" ? "Avoid" : "AvoidPending";
    if (context.state.meteor.pyretic) {
      avoidance = "";
    }
    return {
      alerts: [
        callout(`meteorCleanse${count}${avoidance}`, {
          id: context.capture.outputId,
          expiresAtMs: context.capture.expiresAtMs,
          severity: "info",
          values: {
            target1: players[0] ?? "",
            target2: players[1] ?? "",
            direction: direction(context),
          },
        }),
      ],
    };
  },
} satisfies EncounterTrigger<State, GuidanceCapture>;

const doomDirection = {
  ...doomEarly,
  id: "doom-cleanse",
  eventKind: "GainsEffect",
  guard: ({ state }) => !state.meteor.pyretic,
  request: requestSelf,
  postRun: (context) => {
    if (context.query?.kind !== "positions" || context.state.meteor.pattern === null) {
      return undefined;
    }
    const decision = doomEarly.postRun(context);
    if (decision.alerts === undefined) {
      return decision;
    }
    return {
      alerts: [
        ...decision.alerts,
        callout(`meteorDirection.${direction(context)}`, {
          display: false,
          severity: "info",
          expiresAtMs: context.capture.expiresAtMs,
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
      const kind = npc === undefined ? undefined : elements[npc];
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
    task: { key: () => "light-window", policy: "once" },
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
  stoneThreeEarly,
  stoneThreeDirection,
  doomEarly,
  doomDirection,
  missingDoomsEarly,
  missingDoomsDirection,
  {
    id: "portent-self",
    eventKind: "GainsEffect",
    match: { effectId: ["129E", "129F"] },
    condition: isYou,
    delayMs: beforeEffectExpires(5300),
    postRun: ({ event, context }) => ({
      alerts: [
        callout(
          `portent${event.effectId === "129E" ? "Wind" : "Dark"}${readR12sOptions(context.options).portentStrategy}`,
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
          `portent${state.meteor.pyretic ? "Fire" : "Earth"}${readR12sOptions(context.options).portentStrategy}`,
          { severity: "info" },
        ),
      ],
    }),
  },
] satisfies EncounterTriggers<State>;

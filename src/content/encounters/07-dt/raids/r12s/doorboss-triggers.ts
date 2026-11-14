import {
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  callout,
  memoryNpcId,
  memoryPosition,
} from "$src/content/api";

import { actOneSafeSpots, curtainSafeSpot, observeBlob, observeOrb } from "./doorboss-model";
import { roleGroup } from "./party";
import { readR12sOptions } from "./settings";
import type { State } from "./state";

function safeSpotAlert(
  key: string,
  directions: readonly string[],
  values: Readonly<Record<string, string>> = {},
) {
  const [first, second] = directions;
  if (first === undefined) {
    return callout(key, { values });
  }
  if (second === undefined) {
    return callout(`${key}One`, { values: { ...values, first } });
  }
  return callout(`${key}Two`, { values: { ...values, first, second } });
}

const cleaves = { "40C": "front", "40D": "right", "40E": "back", "40F": "left" } as const;
const cleaveFor = (count: string) =>
  Object.entries(cleaves).find(([key]) => key === count)?.[1] ?? null;

function grotesquerie({ event, state, world: current }: RuleContext<"GainsEffect", State>) {
  const self = current.player.matches(event.targetId);
  if (event.effectId === "129A" && !self && roleGroup(current, event.targetId) !== true) {
    return roleGroup(current, event.targetId) === undefined
      ? { diagnostic: "insufficientEvidence" as const }
      : undefined;
  }
  if (event.effectId === "1299" && !self) {
    return undefined;
  }
  const key = event.effectId === "1299" ? "grotesquerieSpread" : "grotesquerieStack";
  const messageKey =
    event.effectId === "1299" && state.phase !== "doorboss"
      ? "grotesquerieCurtainSpread"
      : `${key}${state.doorboss.cleave === null ? "" : "Cleave"}`;
  return {
    alerts: [
      callout(messageKey, {
        severity: "info",
        durationMs: 17000,
        values: {
          target: self ? "self" : "other",
          player: event.target,
          cleave: state.doorboss.cleave ?? "unknown",
        },
      }),
    ],
  };
}

type CurtainCapture = { outputId: string; expiresAtMs: number };
const curtainRelease = {
  id: "curtain-release",
  eventKind: "LosesEffect",
  match: { effectId: "1291" },
  condition: ({ event, state, world }) =>
    state.phase === "curtainCall" && world.player.matches(event.targetId),
  capture: ({ nowMs }) => ({ outputId: `curtain-release:${nowMs}`, expiresAtMs: nowMs + 3000 }),
  postRun: ({ context, state, capture }) => {
    const corner = state.doorboss.curtainCorner;
    const alert =
      corner === null || readR12sOptions(context.options).curtainCallStrat === "ns"
        ? callout("avoidBlobs")
        : safeSpotAlert("curtainSafe", [corner, corner === "NE" ? "SW" : "SE"]);
    return {
      alerts: [
        { ...alert, durationMs: undefined, id: capture.outputId, expiresAtMs: capture.expiresAtMs },
      ],
    };
  },
} satisfies EncounterTrigger<State, CurtainCapture>;

const curtainDirection = {
  ...curtainRelease,
  id: "curtain-direction",
  eventKind: "LosesEffect",
  guard: ({ context, state }) =>
    readR12sOptions(context.options).curtainCallStrat === "ns" &&
    state.doorboss.curtainCorner !== null,
  request: ({ world }) =>
    world.player.id === undefined
      ? undefined
      : { actorIds: [world.player.id], maxAgeMs: 100, timeoutMs: 1000 },
  postRun: ({ state, query, world, capture }) => {
    const point =
      query?.kind === "positions"
        ? query.positions.find((sample) => world.player.matches(sample.actorId))
        : undefined;
    const direction =
      point === undefined ? undefined : curtainSafeSpot(state.doorboss.curtainCorner, point);
    if (direction === undefined) {
      return undefined;
    }
    return {
      alerts: [
        callout(`global.dir${direction}`, {
          id: capture.outputId,
          expiresAtMs: capture.expiresAtMs,
        }),
        callout(`global.dir${direction}`, { display: false, expiresAtMs: capture.expiresAtMs }),
      ],
    };
  },
} satisfies EncounterTrigger<State, CurtainCapture>;

export const doorbossTriggers = [
  {
    id: "mortal-slayer",
    eventGroup: "mortalSlayer",
    events: {
      AddedCombatant: {
        match: { name: "Lindwurm", npcBaseId: ["19200", "19201"] },
        updateState: ({ event, state, world }) => {
          const id = world.actor(event.id).id;
          if (id === undefined || event.x === "") {
            return state;
          }
          return {
            ...state,
            doorboss: observeOrb(
              state.doorboss,
              id,
              event.npcBaseId === "19200" ? "purple" : "green",
              event.x,
            ),
          };
        },
        initialLocalState: () => ({ notifiedAtMs: -12000 }),
        postRun: ({ state, world: current, localState, nowMs }) => {
          const side = state.doorboss.purpleSide;
          if (side === null || state.doorboss.conflictingOrbs) {
            return { diagnostic: "insufficientEvidence" };
          }
          if (nowMs < Number(localState.notifiedAtMs) + 12000) {
            return undefined;
          }
          const role = current.player.role();
          return {
            localState: { notifiedAtMs: nowMs },
            alerts: [
              callout(`mortalTanks${side}`, { severity: role === "tank" ? "alert" : "info" }),
            ],
          };
        },
        instance: () => "orbs",
      },
      ActionEffect: {
        match: { abilityId: "B495" },
        updateState: ({ state }) => ({
          ...state,
          doorboss: { ...state.doorboss, orbs: {}, purpleSide: null, conflictingOrbs: false },
        }),
      },
    },
  },
  {
    id: "blob-safe-patterns",
    eventKind: "CombatantMemory",
    match: { change: "Add" },
    postRun: ({ event, state }) => {
      if (memoryNpcId(event) !== "1EBF29") {
        return undefined;
      }
      const point = memoryPosition(event);
      return point === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { state: { ...state, doorboss: observeBlob(state.doorboss, point) } };
    },
  },
  {
    id: "grotesquerie",
    eventKind: "GainsEffect",
    match: { effectId: ["DE6", "129A", "1299"] },
    condition: ({ event, world: current }) =>
      event.effectId !== "DE6" || current.player.matches(event.targetId),
    delayMs: ({ event }) => (event.effectId === "DE6" ? 0 : 200),
    instance: (event) => event.effectId,
    updateState: ({ event, state }) => {
      const cleave = event.effectId === "DE6" ? cleaveFor(event.count) : null;
      return cleave === null ? state : { ...state, doorboss: { ...state.doorboss, cleave } };
    },
    postRun: (context) => (context.event.effectId === "DE6" ? undefined : grotesquerie(context)),
  },
  {
    id: "ravenous-reach-one",
    eventKind: "ActionEffect",
    match: { abilityId: ["B49A", "B49B"], source: "Lindwurm" },
    condition: ({ state }) => state.phase === "doorboss",
    postRun: ({ event, state }) => {
      const reach = event.abilityId === "B49A" ? "W" : "E";
      return {
        state: { ...state, doorboss: { ...state.doorboss, reach } },
        alerts: [callout(`global.dir${reach}`, { severity: "info" })],
      };
    },
  },
  {
    id: "act-one-safe-spots",
    eventKind: "ActionEffect",
    match: { abilityId: "B49D", source: "Lindwurm" },
    delayMs: 300,
    suppressMs: 9999000,
    postRun: ({ state, world: current }) => {
      const role = current.player.role();
      const directions = actOneSafeSpots(state.doorboss, role === "tank");
      return role === undefined || directions.length === 0
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [{ ...safeSpotAlert("actSafe", directions), severity: "info" }] };
    },
  },
  {
    id: "act-one-targets",
    eventKind: "headMarker",
    match: { markerId: ["00A1", "0158"] },
    postRun: ({ event, state, world: current }) => {
      const self = current.player.matches(event.targetId);
      const role = current.player.role();
      const tankbuster = event.markerId === "0158";
      if ((tankbuster && !self) || (!tankbuster && role === "tank")) {
        return undefined;
      }
      if (!tankbuster && role === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const key = tankbuster ? "actTank" : `actStack${self ? "Self" : "Other"}`;
      return {
        alerts: [
          {
            ...safeSpotAlert(key, actOneSafeSpots(state.doorboss, tankbuster), {
              player: event.target,
            }),
            durationMs: 5100,
          },
        ],
      };
    },
  },
  {
    id: "curtain-chains",
    eventKind: "GainsEffect",
    condition: ({ event, state, world: current }) =>
      state.phase === "curtainCall" && current.player.matches(event.targetId),
    match: { effectId: "1291" },
    postRun: ({ state }) => {
      const corner = state.doorboss.curtainCorner;
      const directions = corner === null ? [] : [corner, corner === "NE" ? "SW" : "SE"];
      return { alerts: [{ ...safeSpotAlert("curtainChains", directions), severity: "info" }] };
    },
  },
  curtainRelease,
  curtainDirection,
] satisfies EncounterTriggers<
  State,
  {
    mortalSlayer: "AddedCombatant" | "ActionEffect";
  }
>;

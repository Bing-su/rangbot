import { type EncounterTriggers, type RuleContext, callout, isCardinal } from "$src/content/api";

import { actorDirection } from "./arena";
import { solveIdyllic, visionFour, visionStacks } from "./idyllic-model";
import { idyllicTetherPlan } from "./idyllic-strategy";
import { meteorTowerAssignment } from "./meteor";
import {
  collectAbility,
  collectClone,
  collectLock,
  playerClone,
  playerTether,
} from "./replication-two";
import { readR12sOptions } from "./settings";
import { type State, advancePhase } from "./state";

function fourAlert(state: State, playerId: string | undefined, durationMs = 3000) {
  const assignment = visionFour(state.idyllic, playerId);
  if (assignment === undefined) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  return {
    alerts: [
      callout(state.idyllic.pair > 3 ? "idyllicTowers" : "idyllicPair", {
        severity: assignment.personal ? "alert" : "info",
        durationMs,
        values: { first: assignment.first, second: assignment.second },
      }),
    ],
  };
}

function stackAlert(state: State, second: boolean) {
  const directions = visionStacks(state.idyllic, second);
  if (directions?.length === 2) {
    return {
      alerts: [
        callout("idyllicStackDirections", {
          values: { first: directions[0] ?? "", second: directions[1] ?? "" },
        }),
      ],
    };
  }
  const first = state.idyllic.spawned[0];
  if (first === undefined) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  const cardinal = isCardinal(first.direction) !== second;
  return { alerts: [callout(cardinal ? "idyllicStackCardinals" : "idyllicStackIntercardinals")] };
}

function collectIdyllicTether(
  { event, world, state }: RuleContext<"Tether", State>,
  kind: "clone" | "lock" | "ability",
): State {
  const sourceId = world.actor(event.sourceId).id;
  const playerId = world.actor(event.targetId).id;
  const direction = actorDirection(world, event.sourceId);
  if (sourceId === undefined || playerId === undefined || direction === undefined) {
    return state;
  }
  let collection = state.idyllic.collection;
  if (kind === "clone") {
    collection = collectClone(collection, { cloneId: sourceId, playerId, direction });
  } else if (kind === "lock") {
    collection = collectLock(collection, { sourceId, playerId, direction });
  } else {
    collection = collectAbility(collection, {
      sourceId,
      direction,
      ability: event.id === "0170" ? "defamation" : "stack",
    });
  }
  const idyllic = {
    ...state.idyllic,
    collection,
    // Understudy assignments precede the first vision; repeated tethers cannot reset progress.
    vision: kind === "clone" ? (state.idyllic.vision ?? 0) : state.idyllic.vision,
  };
  return { ...state, idyllic: { ...idyllic, plan: idyllic.plan ?? solveIdyllic(idyllic) ?? null } };
}

function initialTether(state: State, playerId: string | undefined, strategy: string) {
  const collection = state.idyllic.collection;
  const first = collection.abilities.find((value) => value.direction === "N")?.ability;
  if (collection.conflicting || (first !== "stack" && first !== "defamation")) {
    return callout("idyllicGetTether", { severity: "info", durationMs: 7000 });
  }
  const clone = playerClone(collection, playerId);
  const plan =
    clone === undefined ? undefined : idyllicTetherPlan(strategy, clone.direction, first);
  const basicKey = clone === undefined ? "idyllicGetLater" : "idyllicGetLaterClone";
  return callout(plan?.messageKey ?? basicKey, {
    speechKey: plan === undefined ? basicKey : "idyllicGetTetherSpeech",
    severity: "info",
    durationMs: 7000,
    values: plan?.values ?? { later: first, clone: clone?.direction ?? "N" },
  });
}

function observeVision(state: State, vision: number): State {
  if (state.idyllic.vision !== null && state.idyllic.vision >= vision) {
    return state;
  }
  return { ...state, idyllic: { ...state.idyllic, vision } };
}

export const idyllicTriggers = [
  {
    id: "idyllic-vision-progress",
    eventKind: "ActionEffect",
    match: { abilityId: ["BE95", "B4F2", "B51C", "B4EC"], source: "Lindwurm" },
    updateState: ({ event, state }) => {
      if (event.abilityId === "BE95") {
        return state.phase === "idyllic" ? observeVision(state, 3) : state;
      }
      if (event.abilityId === "B4F2") {
        return observeVision(advancePhase(state, "idyllic"), 3);
      }
      if (event.abilityId === "B51C") {
        return observeVision(advancePhase(state, "idyllic"), 5);
      }
      return state.phase === "idyllic" || state.phase === "reenactment2"
        ? observeVision(state, 6)
        : state;
    },
  },
  {
    id: "idyllic-final-vision-progress",
    eventKind: "ActionEffect",
    match: { abilityId: "B51E", source: "Lindschrat" },
    updateState: ({ state }) => observeVision(advancePhase(state, "reenactment2"), 8),
  },
  {
    id: "twisted-vision",
    eventKind: "StartsUsing",
    match: { abilityId: "BBE2", source: "Lindwurm" },
    suppressMs: 1000,
    updateState: ({ state }) =>
      state.idyllic.vision === null ? state : observeVision(state, state.idyllic.vision + 1),
    postRun: ({ state, event, world }) => {
      if (state.idyllic.vision === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      if (state.idyllic.vision === 4) {
        return fourAlert(state, world.player.id, 10000);
      }
      if (state.idyllic.vision === 5) {
        const assignment = meteorTowerAssignment(state, world);
        return {
          alerts: [
            callout(assignment === undefined ? "idyllicCheckTower" : `idyllic${assignment}Tower`, {
              durationMs: event.castTimeMs + 4100,
            }),
          ],
        };
      }
      if (state.idyllic.vision === 7) {
        const { sides, platform } = state.idyllic.visionSeven;
        return {
          alerts: [
            callout(
              sides === null || platform === null
                ? "idyllicSafePlatform"
                : `idyllicPlatform${sides}${platform}`,
              { severity: "info", durationMs: event.castTimeMs + 4500 },
            ),
          ],
        };
      }
      return state.idyllic.vision === 8 ? stackAlert(state, true) : undefined;
    },
  },
  {
    id: "idyllic-spawn-order",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: "11D2" },
    condition: ({ state }) => state.phase === "idyllic",
    initialLocalState: () => ({ announced: 0 }),
    updateState: ({ state, event, world }) => {
      const direction = actorDirection(world, event.id);
      const id = world.actor(event.id).id;
      if (
        id === undefined ||
        direction === undefined ||
        state.idyllic.spawned.some((clone) => world.actor(event.id).matches(clone.id))
      ) {
        return state;
      }
      return {
        ...state,
        idyllic: {
          ...state.idyllic,
          spawned: [...state.idyllic.spawned, { id, direction }],
        },
      };
    },
    postRun: ({ state, localState }) => {
      const first = state.idyllic.spawned[0];
      if (first === undefined || localState.announced === 1) {
        return undefined;
      }
      return {
        localState: { announced: 1 },
        alerts: [
          callout(
            isCardinal(first.direction) ? "idyllicFirstCardinal" : "idyllicFirstIntercardinal",
            { severity: "info" },
          ),
        ],
      };
    },
  },
  {
    id: "idyllic-clone-tethers",
    eventKind: "Tether",
    match: { id: "0175", source: "Understudy" },
    condition: ({ state }) => state.phase === "idyllic",
    updateState: (context) => collectIdyllicTether(context, "clone"),
    instance: (event) => event.targetId,
    suppressMs: 1000,
    postRun: ({ event, world }) => {
      if (!world.player.matches(event.targetId)) {
        return undefined;
      }
      const direction = actorDirection(world, event.sourceId);
      return {
        alerts: [
          callout(direction === undefined ? "idyllicCloneTether" : "idyllicCloneTetherDirection", {
            severity: "info",
            values: { direction: direction ?? "N" },
          }),
        ],
      };
    },
  },
  {
    id: "idyllic-ability-tethers",
    eventKind: "Tether",
    match: { id: ["0170", "0171"] },
    condition: ({ state }) => state.phase === "idyllic",
    updateState: (context) => collectIdyllicTether(context, "ability"),
    delayMs: 100,
    instance: (event) => `${event.id}:${event.targetId}`,
    suppressMs: 1000,
    postRun: ({ event, state, world, context }) =>
      world.player.matches(event.targetId)
        ? {
            alerts: [
              initialTether(
                state,
                world.player.id,
                readR12sOptions(context.options).replication4Strategy,
              ),
            ],
          }
        : undefined,
  },
  {
    id: "idyllic-locked-tethers",
    eventKind: "Tether",
    match: { id: "0175", source: "Lindschrat" },
    condition: ({ state }) => state.phase === "idyllic",
    updateState: (context) => collectIdyllicTether(context, "lock"),
    delayMs: 100,
    instance: (event) => event.targetId,
    suppressMs: 1000,
    postRun: ({ state, event, world }) => {
      if (!world.player.matches(event.targetId)) {
        return undefined;
      }
      const direction = actorDirection(world, event.sourceId);
      const ability = playerTether(state.idyllic.collection, world.player.id)?.ability;
      if (
        state.idyllic.collection.conflicting ||
        (ability !== "stack" && ability !== "defamation")
      ) {
        return { diagnostic: "insufficientEvidence" };
      }
      const origin = state.idyllic.cleaveOrigin;
      return {
        alerts: [
          callout(
            `idyllicLocked${ability}${direction === undefined || origin === null ? "" : "Direction"}`,
            { durationMs: 8000, values: { direction: direction ?? "N", origin: origin ?? "N" } },
          ),
        ],
      };
    },
  },
  {
    id: "idyllic-actors",
    eventKind: "StartsUsing",
    match: { abilityId: ["B50F", "B510", "B511"], source: "Lindschrat" },
    updateState: ({ event, state }) => {
      const actors = { ...state.idyllic.actors };
      if (event.abilityId === "B50F") {
        actors.ew = event.sourceId;
      }
      if (event.abilityId === "B510") {
        actors.ns = event.sourceId;
      }
      if (event.abilityId === "B511") {
        actors.snaking = event.sourceId;
      }
      let origin = state.idyllic.cleaveOrigin;
      if (event.abilityId === "B510" && typeof event.y === "number") {
        origin = event.y < 100 ? "N" : "S";
      }
      return { ...state, idyllic: { ...state.idyllic, actors, cleaveOrigin: origin } };
    },
    postRun: ({ event, state }) =>
      event.abilityId === "B510" && state.idyllic.cleaveOrigin !== null
        ? {
            alerts: [
              callout("idyllicGusher", {
                severity: "info",
                values: { direction: state.idyllic.cleaveOrigin },
              }),
            ],
          }
        : undefined,
  },
  {
    id: "vision-four-pairs",
    eventKind: "ActionEffect",
    match: { abilityId: ["B519", "B517"], source: "Lindschrat" },
    condition: ({ state }) => state.idyllic.vision === 4 && state.idyllic.pair < 4,
    suppressMs: 1000,
    updateState: ({ state }) => ({
      ...state,
      idyllic: { ...state.idyllic, pair: state.idyllic.pair + 1 },
    }),
    postRun: ({ state, world }) =>
      fourAlert(state, world.player.id, state.idyllic.pair === 4 ? 5000 : 3000),
  },
  {
    id: "temporal-eight",
    eventKind: "ActionEffect",
    match: { abilityId: "B51D", source: "Lindschrat" },
    condition: ({ state, event, world }) =>
      world.actor(event.sourceId).matches(state.idyllic.actors.ew ?? undefined) ||
      world.actor(event.sourceId).matches(state.idyllic.actors.ns ?? undefined),
    suppressMs: 1000,
    instance: (event) => event.sourceId,
    updateState: ({ state, event, world }) => {
      const actors = state.idyllic.actors;
      const sides = world.actor(event.sourceId).matches(actors.ew ?? undefined)
        ? "frontBack"
        : "sides";
      return { ...state, idyllic: { ...state.idyllic, visionEight: sides } };
    },
    postRun: ({ state }) =>
      state.idyllic.visionEight === null
        ? undefined
        : { alerts: [callout(`idyllicLater${state.idyllic.visionEight}`, { severity: "info" })] },
  },
  {
    id: "temporal-seven",
    eventKind: "AbilityExtra",
    match: { id: "B4D9" },
    updateState: ({ state, event, world }) => {
      const actors = state.idyllic.actors;
      const next = { ...state.idyllic.visionSeven };
      if (world.actor(event.sourceId).matches(actors.ew ?? undefined)) {
        next.sides = "frontBack";
      }
      if (world.actor(event.sourceId).matches(actors.ns ?? undefined)) {
        next.sides = "sides";
      }
      if (
        world.actor(event.sourceId).matches(actors.snaking ?? undefined) &&
        typeof event.x === "number"
      ) {
        next.platform = event.x < 100 ? "E" : "W";
      }
      return { ...state, idyllic: { ...state.idyllic, visionSeven: next } };
    },
    postRun: ({ state }) => {
      const pattern = state.idyllic.visionSeven;
      if (pattern.sides === null || pattern.platform === null || pattern.announced) {
        return undefined;
      }
      return {
        state: {
          ...state,
          idyllic: { ...state.idyllic, visionSeven: { ...pattern, announced: true } },
        },
        alerts: [callout(`idyllicLater${pattern.sides}${pattern.platform}`, { severity: "info" })],
      };
    },
  },
  {
    id: "vision-six-stacks",
    eventKind: "ActionEffect",
    match: { abilityId: "BBE2", source: "Lindwurm" },
    condition: ({ state }) => state.idyllic.vision === 6,
    suppressMs: 1000,
    postRun: ({ state }) => stackAlert(state, false),
  },
  {
    id: "vision-eight-cleaves",
    eventKind: "ActionEffect",
    match: { abilityId: "BE5D", source: "Lindwurm" },
    condition: ({ state }) => state.idyllic.vision === 8,
    postRun: ({ state }) =>
      state.idyllic.visionEight === null
        ? undefined
        : {
            state: { ...state, idyllic: { ...state.idyllic, visionEight: null } },
            alerts: [callout(`idyllicDodge${state.idyllic.visionEight}`)],
          },
  },
] satisfies EncounterTriggers<State>;

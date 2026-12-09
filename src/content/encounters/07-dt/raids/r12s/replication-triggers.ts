import { type Direction8, callout } from "$src/content/api";

import { actorDirection } from "./arena";
import {
  type PlayerAssignment,
  type ReplicationStrategy,
  type TetherAbility,
  cloneFollowup,
  collectAbility,
  collectClone,
  collectLock,
  desiredTether,
  firstCloneReplay,
  initialPosition,
  playerAssignment,
  playerClone,
  playerTether,
  solveReplication,
} from "./replication-two";
import type { Triggers } from "./settings";
import { type State, advancePhase } from "./state";

const tetherAbilities = new Map<string, TetherAbility>([
  ["016F", "projection"],
  ["0170", "defamation"],
  ["0171", "stack"],
  ["0176", "boss"],
]);

function initialTetherAlert(direction: Direction8 | undefined, strategy: ReplicationStrategy) {
  if (direction === undefined) {
    return callout("replicationGetany", { severity: "info" });
  }
  if (strategy === "none") {
    return callout("replicationGetClone", { severity: "info", values: { direction } });
  }
  const instruction = desiredTether(direction, strategy);
  const label = strategy === "dn" ? "Direction" : "Clone";
  return callout(`replicationGet${instruction.ability}${label}`, {
    severity: "info",
    values: { direction, rotation: instruction.rotation ?? "none" },
  });
}

function assignmentAlert(assignment: PlayerAssignment, strategy: ReplicationStrategy) {
  const position = initialPosition(assignment, strategy);
  const direction = assignment.tetherDirection;
  let messageKey = `replicationAssigned${assignment.ability}`;
  if (position !== undefined) {
    messageKey = "replicationPlacementPosition";
  }
  if (direction !== null) {
    messageKey =
      position === undefined
        ? "replicationPlacementDirection"
        : "replicationPlacementDirectionPosition";
  }
  return callout(messageKey, {
    severity: "info",
    values: { ability: assignment.ability, position: position ?? "", direction: direction ?? "" },
  });
}

function announceAssignment(
  state: State,
  playerId: string | undefined,
  strategy: ReplicationStrategy,
) {
  const current = state.replication2;
  const tether = playerTether(current.collection, playerId);
  const clone = playerClone(current.collection, playerId);
  const personal =
    tether === undefined || clone === undefined
      ? undefined
      : {
          playerId: clone.playerId,
          cloneDirection: clone.direction,
          ability: tether.ability,
          tetherDirection: tether.direction,
        };
  const assignment = playerAssignment(current.plan, playerId) ?? personal;
  if (current.assignmentAnnounced) {
    return { state };
  }
  if (current.collection.conflicting) {
    return { state, diagnostic: "insufficientEvidence" as const };
  }
  if (assignment === undefined) {
    if (tether === undefined) {
      return { state, diagnostic: "insufficientEvidence" as const };
    }
    return {
      state: { ...state, replication2: { ...current, assignmentAnnounced: true } },
      alerts: [callout(`replicationAssigned${tether.ability}`, { severity: "info" })],
    };
  }
  return {
    state: { ...state, replication2: { ...current, assignmentAnnounced: true } },
    alerts: [assignmentAlert(assignment, strategy)],
  };
}

function observeReenactment({ state }: { state: State }): State {
  if (state.phase === "replication2") {
    return { ...state, phase: "reenactment1" };
  }
  if (state.phase === "idyllic") {
    return { ...state, phase: "reenactment2" };
  }
  return state;
}

function observeReplication(state: State, observedPull: boolean): State {
  if (state.phase === "replication2") {
    return { ...state, replicationCounter: 2 };
  }
  // A cut start can see a later Replication with the same ID.
  if (observedPull || state.phase === "slaughtershed") {
    return advancePhase(state, "replication1");
  }
  return state;
}

function observeStaging(state: State, bossId: string): State {
  if (state.phase === "replication2") {
    return { ...state, replication2: { ...state.replication2, bossId } };
  }
  return state;
}

export const replicationTriggers = [
  {
    id: "replication-lifecycle",
    eventGroup: "replicationLifecycle",
    events: {
      StartsUsing: {
        match: { abilityId: ["B4D8", "B4E1", "B4EC"], source: "Lindwurm" },
        suppressMs: 1000,
        instance: (event) => event.abilityId,
        updateState: ({ event, state, world }) => {
          if (event.abilityId === "B4D8") {
            return observeReplication(state, world.combatStart() !== undefined);
          }
          if (event.abilityId === "B4E1") {
            return observeStaging(state, event.sourceId);
          }
          return event.abilityId === "B4EC" ? observeReenactment({ state }) : state;
        },
      },
      ActionEffect: {
        match: { abilityId: ["B4D8", "B4E1", "B4EC"], source: "Lindwurm" },
        updateState: ({ event, state, world }) => {
          if (event.abilityId === "B4D8") {
            return observeReplication(state, world.combatStart() !== undefined);
          }
          if (event.abilityId === "B4E1") {
            return observeStaging(state, event.sourceId);
          }
          return observeReenactment({ state });
        },
      },
      AddedCombatant: {
        match: { name: "Understudy" },
        condition: ({ state }) => state.phase === "replication1",
        updateState: ({ state }) => ({ ...state, phase: "replication2" }),
      },
    },
  },
  {
    id: "replication-two-tethers",
    eventKind: "Tether",
    match: { id: ["0175", "016F", "0170", "0171", "0176"] },
    condition: ({ state }) => state.phase === "replication2" && state.replication2.plan === null,
    delayMs: ({ state, event }) =>
      event.id === "0175" && state.replicationCounter === 2 ? 200 : 0,
    task: { key: () => "tether-window", policy: "keepPending" },
    updateState: (context) => {
      const { event, state, world } = context;
      const current = state.replication2;
      const sourceId = world.actor(event.sourceId).id;
      const playerId = world.actor(event.targetId).id;
      if (sourceId === undefined || (event.id === "0175" && playerId === undefined)) {
        return state;
      }
      const direction = actorDirection(world, event.sourceId);
      let collection = current.collection;
      if (
        event.id === "0175" &&
        state.replicationCounter === 1 &&
        direction !== undefined &&
        playerId !== undefined
      ) {
        collection = collectClone(collection, {
          cloneId: sourceId,
          playerId,
          direction,
        });
      } else if (event.id === "0175" && state.replicationCounter === 2 && playerId !== undefined) {
        if (world.actor(event.sourceId).matches(current.bossId ?? undefined)) {
          collection = collectLock(collection, {
            sourceId,
            playerId,
            direction: null,
          });
        } else if (direction !== undefined) {
          collection = collectLock(collection, {
            sourceId,
            playerId,
            direction,
          });
        }
      } else {
        const ability = tetherAbilities.get(event.id);
        if (ability !== undefined && (ability === "boss" || direction !== undefined)) {
          collection = collectAbility(collection, {
            sourceId,
            direction: ability === "boss" ? null : (direction ?? null),
            ability,
          });
        }
      }
      return { ...state, replication2: { ...current, collection } };
    },
    postRun: ({ event, state, world, context }) => {
      const current = state.replication2;
      if (event.id === "0175" && state.replicationCounter === 1) {
        if (!world.player.matches(event.targetId)) {
          return undefined;
        }
        const clone = playerClone(current.collection, world.player.id);
        return {
          alerts: [
            callout(clone === undefined ? "replicationClone" : "replicationCloneDirection", {
              severity: "info",
              values: { direction: clone?.direction ?? "unknown" },
            }),
          ],
        };
      }
      const strategy = context.options.replication2Strategy;
      if (event.id !== "0175") {
        if (current.initialAnnounced) {
          return undefined;
        }
        const clone = playerClone(current.collection, world.player.id);
        return {
          state: { ...state, replication2: { ...current, initialAnnounced: true } },
          alerts: [initialTetherAlert(clone?.direction, strategy)],
        };
      }
      const plan = solveReplication(current.collection, true);
      const next = { ...state, replication2: { ...current, plan: plan ?? null } };
      // Personal locks have their own 100 ms warning; only absence needs the full collection.
      return playerTether(current.collection, world.player.id) === undefined
        ? announceAssignment(next, world.player.id, strategy)
        : { state: next };
    },
  },
  {
    id: "replication-two-personal-lock",
    eventKind: "Tether",
    match: { id: "0175" },
    condition: ({ event, state, world }) =>
      state.phase === "replication2" &&
      state.replicationCounter === 2 &&
      world.player.matches(event.targetId),
    delayMs: 100,
    postRun: ({ state, world, context }) =>
      announceAssignment(state, world.player.id, context.options.replication2Strategy),
  },
  {
    id: "replication-two-first-clone-replay",
    eventKind: "StartsUsing",
    match: { abilityId: ["B52E", "B52F"], source: "Lindwurm" },
    postRun: ({ event, state, world }) => {
      const plan = state.replication2.plan;
      const output =
        plan === null
          ? undefined
          : firstCloneReplay(plan, world.player.id, event.abilityId === "B52E");
      return output === undefined
        ? {
            alerts: [
              callout(
                event.abilityId === "B52E" ? "replicationReplayNear" : "replicationReplayFar",
                {
                  severity: "info",
                },
              ),
            ],
            diagnostic: "insufficientEvidence",
          }
        : { alerts: [callout(output.messageKey, { severity: "info", values: output.values })] };
    },
  },
  {
    id: "heavy-slam",
    eventKind: "ActionEffect",
    match: { abilityId: "B4E7", source: "Lindwurm" },
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const ability =
        playerAssignment(state.replication2.plan, world.player.id)?.ability ??
        playerTether(state.replication2.collection, world.player.id)?.ability;
      return {
        alerts: [
          callout(
            ability === "projection" ? "replicationHeavySlamLookAway" : "replicationHeavySlam",
          ),
        ],
      };
    },
  },
  {
    id: "replication-two-side-replay-followup",
    eventKind: "ActionEffect",
    match: { abilityId: ["B922", "BE5D", "B8E1"], source: "Lindwurm" },
    instance: (event) => event.abilityId,
    suppressMs: 9999000,
    condition: ({ state }) => state.phase === "reenactment1",
    postRun: ({ state, world, event }) => {
      const plan = state.replication2.plan;
      if (plan === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      let step: "second" | "third" | "fourth" = "fourth";
      if (event.abilityId === "B922") {
        step = "second";
      }
      if (event.abilityId === "BE5D") {
        step = "third";
      }
      const output = cloneFollowup(plan, world.player.id, step);
      return output === undefined
        ? undefined
        : { alerts: [callout(output.messageKey, { severity: output.severity })] };
    },
  },
  {
    id: "replication-two-dn-replay-followup",
    eventKind: "ActionEffect",
    match: { abilityId: ["B8E1", "BBE3", "BE5D"], source: "Lindwurm" },
    instance: (event) => event.abilityId,
    suppressMs: 9999000,
    condition: ({ event, state }) =>
      state.phase === "reenactment1" &&
      state.replication2.plan?.detectedStrategy === "dn" &&
      (event.abilityId === "B8E1" || state.replication2.followupStarted),
    postRun: ({ event, state }) => {
      if (event.abilityId === "B8E1") {
        return {
          state: { ...state, replication2: { ...state.replication2, followupStarted: true } },
        };
      }
      return {
        alerts: [callout(event.abilityId === "BBE3" ? "replicationCloneStacksEW" : "global.dirN")],
      };
    },
  },
] satisfies Triggers;

import { type EncounterTriggers, type RuleContext, callout } from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

import { completeParty } from "./party";
import { collectDebuff, fireLayout, replicationAssignment } from "./replication-one-model";
import type { State } from "./state";

function fireClone(world: RuleContext["world"], actorId: string): boolean {
  const position = world.actorPosition(actorId, { maxAgeMs: 1000 });
  if (position.kind !== "available") {
    return false;
  }
  const point = position.observation.event;
  return (
    point.x % 1 !== 0 || point.y % 1 !== 0 || (point.heading !== undefined && point.heading !== 0)
  );
}

export const replicationOneTriggers = [
  {
    id: "replication-one-debuffs",
    eventKind: "GainsEffect",
    match: { effectId: ["CFB", "B79"] },
    condition: ({ state }) => !state.replication1.followup,
    initialLocalState: () => ({ announced: 0 }),
    updateState: ({ event, state, world }) => {
      const id = world.actor(event.targetId).id;
      return id === undefined
        ? state
        : {
            ...state,
            replication1: collectDebuff(
              state.replication1,
              id,
              event.effectId === "CFB" ? "dark" : "fire",
            ),
          };
    },
    postRun: ({ event, world, localState }) => {
      if (!world.player.matches(event.targetId) || localState.announced === 1) {
        return undefined;
      }
      return {
        localState: { announced: 1 },
        alerts: [
          callout(event.effectId === "CFB" ? "replicationDebuffDark" : "replicationDebuffFire", {
            severity: "info",
          }),
        ],
      };
    },
  },
  {
    id: "replication-one-unmarked",
    eventKind: "GainsEffect",
    match: { effectId: ["CFB", "B79"] },
    condition: ({ state }) => !state.replication1.followup,
    delayMs: 1300,
    suppressMs: 9999000,
    postRun: ({ state, world }) => {
      const assignment = replicationAssignment(
        state.replication1,
        world.player.id,
        completeParty(world),
      );
      if (assignment === "fire" || assignment === "dark") {
        return undefined;
      }
      return {
        alerts: [
          callout(
            assignment === "unmarked" ? "replicationDebuffUnmarked" : "replicationDebuffUncertain",
            { severity: "info" },
          ),
        ],
        diagnostic: assignment === "unknown" ? "insufficientEvidence" : undefined,
      };
    },
  },
  {
    id: "replication-one-followup",
    eventKind: "ActionEffect",
    match: { abilityId: "B527", source: "Lindwurm" },
    suppressMs: 9999000,
    updateState: ({ state }) => ({
      ...state,
      replication1: { ...state.replication1, followup: true },
    }),
  },
  {
    id: "winged-scourge",
    eventKind: "StartsUsing",
    match: { abilityId: ["B4DA", "B4DB"], source: "Lindschrat" },
    suppressMs: 1000,
    postRun: ({ event, state }) => {
      const axis = event.abilityId === "B4DA" ? "NorthSouth" : "EastWest";
      if (state.replication1.followup) {
        return { alerts: [callout(`replicationWinged${axis}Followup`, { severity: "info" })] };
      }
      if (!hasCoordinate(event.x)) {
        return { diagnostic: "insufficientEvidence" };
      }
      const location = event.x < 87 || event.x > 113 ? "EastWest" : "NorthSouth";
      return { alerts: [callout(`replicationWinged${location}${axis}`, { severity: "info" })] };
    },
  },
  {
    id: "top-tier-slam-plan",
    eventKind: "ActionEffect",
    match: { abilityId: "B4D9", source: "Lindschrat" },
    condition: ({ event, state, world, localState }) =>
      state.replication1.followup &&
      localState.finished !== 1 &&
      (state.replication1.fireActor !== null || fireClone(world, event.sourceId)),
    initialLocalState: () => ({ finished: 0 }),
    delayMs: 1000,
    task: { key: () => "locations", policy: "keepPending" },
    updateState: ({ event, state, world }) => {
      // Either fire clone determines the pattern; retain the first like the source collector.
      if (state.replication1.fireActor !== null || !fireClone(world, event.sourceId)) {
        return state;
      }
      return {
        ...state,
        replication1: {
          ...state.replication1,
          fireActor: world.actor(event.sourceId).reference,
        },
      };
    },
    postRun: ({ state, world }) => {
      const actor = state.replication1.fireActor;
      if (actor === null || !world.actor(actor.id).matchesReference(actor)) {
        return { diagnostic: "insufficientEvidence" };
      }
      const point = world.actorPosition(actor.id, { maxAgeMs: 1000 });
      const layout = point.kind === "available" ? fireLayout(point.observation.event) : undefined;
      if (layout === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      const assignment = replicationAssignment(
        state.replication1,
        world.player.id,
        completeParty(world),
      );
      const fire = assignment === "dark";
      let key = fire ? "replicationBaitFire" : "replicationBaitDark";
      if (assignment === "unknown") {
        key = "replicationBaitUncertain";
      }
      return {
        localState: { finished: 1 },
        alerts: [
          callout(key, {
            severity: "info",
            values: {
              first: fire ? layout.fireIn : layout.darkIn,
              second: fire ? layout.fireOut : layout.darkOut,
            },
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;

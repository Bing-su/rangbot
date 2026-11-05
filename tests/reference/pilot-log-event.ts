import type { Event } from "$project/tests/reference/mechanic-contract";
import { actionDamage } from "$src/engine/log/action-damage";
import type { LogEvent } from "$src/engine/log/log-event";
import type { Immutable } from "immer";

// Adapt canonical fields while the offline pilot still uses its older rule vocabulary.
const pilotLogEvent = (event: Immutable<LogEvent>): Event | undefined => {
  // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Unmigrated families have no pilot projection.
  switch (event.kind) {
    case "StartsUsing": {
      return {
        durationMs: event.castTimeMs,
        id: event.abilityId.toUpperCase(),
        kind: event.kind,
        sourceId: event.sourceId.toUpperCase(),
        targetId: event.targetId.toUpperCase(),
      };
    }
    case "Ability":
    case "NetworkAOEAbility": {
      return {
        actionSequence: event.actionSequence.toUpperCase(),
        damage: actionDamage(event),
        id: event.abilityId.toUpperCase(),
        kind: event.kind,
        sourceId: event.sourceId.toUpperCase(),
        targetId: event.targetId.toUpperCase() || undefined,
      };
    }
    case "GainsEffect": {
      return {
        count: event.count.toUpperCase(),
        durationMs: event.durationMs,
        id: event.effectId.toUpperCase(),
        kind: event.kind,
        sourceId: event.sourceId.toUpperCase(),
        targetId: event.targetId.toUpperCase(),
      };
    }
    case "LosesEffect": {
      return {
        count: event.count.toUpperCase(),
        id: event.effectId.toUpperCase(),
        kind: event.kind,
        sourceId: event.sourceId.toUpperCase(),
        targetId: event.targetId.toUpperCase(),
      };
    }
    case "Tether": {
      return {
        id: event.id.toUpperCase(),
        kind: event.kind,
        sourceId: event.sourceId.toUpperCase(),
        targetId: event.targetId.toUpperCase(),
      };
    }
    case "ActorSetPos": {
      return {
        actorId: event.id.toUpperCase(),
        heading: event.heading,
        kind: event.kind,
        x: event.x,
        y: event.y,
      };
    }
    case "RemovedCombatant": {
      return { actorId: event.id.toUpperCase(), kind: event.kind };
    }
    case "AddedCombatant": {
      // An actor can be observed before its position is available.
      const position: { x?: number; y?: number } = {};
      if (event.x !== "") {
        position.x = event.x;
      }
      if (event.y !== "") {
        position.y = event.y;
      }
      return {
        actorId: event.id.toUpperCase(),
        kind: event.kind,
        name: event.name || undefined,
        ...position,
      };
    }
    case "ActorControlExtra": {
      return {
        actorId: event.id.toUpperCase(),
        id: event.category.toUpperCase(),
        kind: event.kind,
        param1: event.param1.toUpperCase(),
      };
    }
    case "SpawnNpcExtra": {
      return {
        actorId: event.id.toUpperCase(),
        id: event.tetherId.toUpperCase(),
        kind: event.kind,
      };
    }
    default: {
      return undefined;
    }
  }
};

export { pilotLogEvent };

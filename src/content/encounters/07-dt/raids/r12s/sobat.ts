import {
  type Direction16,
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  callout,
  direction16,
  headingBearingRadians,
  responses,
  rotate16,
} from "$src/content/api";

import type { State } from "./state";

const turns = new Map<string, number>([
  ["B521", 0],
  ["B522", -4],
  ["B523", -8],
  ["B524", -12],
]);

function behindAlert(direction: Direction16 | undefined) {
  return callout(direction === undefined ? "global.getBehind" : "getBehindDirection", {
    values: { direction: direction ?? "unknown" },
  });
}

// Facing determines the safe side here; tether direction instead uses the arena center.
function actorBehindAlert(world: RuleContext["world"], actorId: string | null) {
  const position = actorId === null ? undefined : world.actorPosition(actorId, { maxAgeMs: 1000 });
  const direction =
    position?.kind === "available" && position.observation.event.heading !== undefined
      ? rotate16(direction16(headingBearingRadians(position.observation.event.heading)), 8)
      : undefined;
  return behindAlert(direction);
}

export const sobatTriggers = [
  {
    id: "double-sobat-shared",
    eventKind: "headMarker",
    match: { markerId: "0256" },
    response: responses.sharedTankBuster(),
  },
  {
    id: "double-sobat-turn",
    eventKind: "ActionEffect",
    match: { abilityId: ["B521", "B522", "B523", "B524"], source: "Lindwurm" },
    suppressMs: 1000,
    postRun: ({ event }) => {
      const source = event.sourceSnapshot;
      const target = event.targetSnapshot;
      const turn = turns.get(event.abilityId);
      if (
        source.x === "" ||
        source.y === "" ||
        target.x === "" ||
        target.y === "" ||
        turn === undefined
      ) {
        return { alerts: [callout("global.getBehind")] };
      }
      const bearing = bearingRadians({ x: source.x, y: source.y }, { x: target.x, y: target.y });
      const direction =
        bearing === undefined ? undefined : rotate16(direction16(bearing), turn + 8);
      return { alerts: [behindAlert(direction)] };
    },
  },
  {
    id: "snaking-kick",
    eventKind: "StartsUsing",
    match: { abilityId: "B527", source: "Lindwurm" },
    delayMs: 100,
    suppressMs: 9999000,
    postRun: ({ event, world }) => ({ alerts: [actorBehindAlert(world, event.sourceId)] }),
  },
  {
    id: "grotesquerie-turn",
    eventKind: "ActionEffect",
    match: { abilityId: "B4EA", source: "Lindwurm" },
    suppressMs: 9999000,
    postRun: ({ state, world }) => ({
      alerts: [actorBehindAlert(world, state.replication2.bossId)],
    }),
  },
  {
    id: "esoteric-finisher",
    eventKind: "StartsUsing",
    match: { abilityId: "B525", source: "Lindwurm" },
    delayMs: ({ event }) => event.castTimeMs,
    postRun: ({ world }) => {
      const role = world.player.role();
      if (role === undefined) {
        return { diagnostic: "insufficientEvidence" };
      }
      return {
        alerts: [
          callout(role === "dps" ? "global.avoidTankCleave" : "finisherTankCleaves", {
            severity: role === "tank" ? "alert" : "info",
          }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;

import { type EncounterTriggers, type RuleContext, callout } from "$src/content/api";
import { currentPhantomJob } from "$src/content/encounters/07-dt/eureka/phantom-job";
import type { PositionOutcome } from "$src/engine/input/position-query";

import type { State } from "./state";

type Bridge = "north" | "south";
type World = RuleContext["world"];
const bridgeCenterY = 315;
const bridgeEvidenceMs = 750;
const bridgePositions = { maxAgeMs: bridgeEvidenceMs };

function observedY(world: World, id: string): number | undefined {
  const position = world.actorPosition(id, bridgePositions);
  return position.kind === "available" ? position.observation.event.y : undefined;
}

function bridgeOf(
  world: World,
  query: PositionOutcome | undefined,
  id: string | undefined,
): Bridge | null {
  if (id === undefined) {
    return null;
  }
  const queried =
    query?.kind === "positions"
      ? query.positions.find((sample) => world.actor(id).matches(sample.actorId))?.y
      : undefined;
  const y = queried ?? observedY(world, id);
  if (y === undefined || y === bridgeCenterY) {
    return null;
  }
  return y < bridgeCenterY ? "north" : "south";
}

function requestPositions(world: World, ...ids: (string | undefined)[]) {
  const actors = new Set<string>();
  for (const id of ids) {
    const canonical = world.actor(id).id;
    if (canonical !== undefined) {
      actors.add(canonical);
    }
  }
  const [first, ...rest] = actors;
  if (first === undefined || [...actors].every((id) => observedY(world, id) !== undefined)) {
    return undefined;
  }
  const actorIds: [string, ...string[]] = [first, ...rest];
  return { actorIds, maxAgeMs: bridgeEvidenceMs, timeoutMs: bridgeEvidenceMs };
}

function phantomCanFreeze(context: Pick<RuleContext, "world">) {
  const job = currentPhantomJob(context);
  return (
    job === null ||
    (job.effectId === "110B" && job.level >= 2) ||
    (job.effectId === "12C5" && job.level >= 1) ||
    (job.effectId === "14D7" && job.level >= 2)
  );
}

export const bridgeTriggers = [
  {
    id: "pronged-passage-seal",
    eventKind: "SystemLogMessage",
    match: { id: "7DC", param1: "1454" },
    updateState: ({ state }) => ({ ...state, bridgeIdols: { north: [], south: [] } }),
  },
  {
    id: "pronged-bhoot-interrupt",
    eventKind: "StartsUsing",
    match: { abilityId: "A903", source: "Tower Bhoot" },
    condition: ({ world }) => world.player.hasCapability("silence"),
    request: ({ event, world }) =>
      requestPositions(
        world,
        event.sourceId,
        world.player.isRole("tank") ? world.player.id : undefined,
      ),
    postRun: ({ event, query, world }) => {
      const bridge = bridgeOf(world, query, event.sourceId);
      if (bridge === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      if (world.player.isRole("tank")) {
        return bridge === bridgeOf(world, query, world.player.id)
          ? { alerts: [callout("interruptBhoot", { severity: "alarm" })] }
          : undefined;
      }
      return { alerts: [callout("interruptBhoot." + bridge, { severity: "info" })] };
    },
  },
  {
    id: "pronged-arcane-spear-first",
    eventKind: "StartsUsing",
    match: { abilityId: "A441", source: "Trap" },
    suppressMs: 1000,
    request: ({ event, world }) => requestPositions(world, event.sourceId, world.player.id),
    postRun: ({ event, query, world }) => {
      const bridge = bridgeOf(world, query, event.sourceId);
      const playerBridge = bridgeOf(world, query, world.player.id);
      if (bridge === null || playerBridge === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      return playerBridge === bridge ? { alerts: [callout("arcaneSpearCharge")] } : undefined;
    },
  },
  {
    id: "pronged-dense-darkness",
    eventKind: "StartsUsing",
    match: { abilityId: "A3A8", source: "Tower Abyss" },
    request: ({ event, world }) => requestPositions(world, event.sourceId),
    postRun: ({ event, query, world }) => {
      const bridge = bridgeOf(world, query, event.sourceId);
      return bridge === null
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout("denseDarkness." + bridge, { severity: "info" })] };
    },
  },
  {
    id: "pronged-ancient-aero",
    eventKind: "StartsUsing",
    match: { abilityId: "A61F", source: "Tower Idol" },
    condition: phantomCanFreeze,
    request: ({ event, world }) => requestPositions(world, event.sourceId, world.player.id),
    postRun: ({ event, query, state, world }) => {
      const actor = world.actor(event.sourceId);
      const bridge = bridgeOf(world, query, actor.id);
      const playerBridge = bridgeOf(world, query, world.player.id);
      if (actor.id === undefined || bridge === null || playerBridge === null) {
        return { diagnostic: "insufficientEvidence" };
      }
      const alreadyCasting = state.bridgeIdols[bridge];
      if (
        bridge !== playerBridge ||
        alreadyCasting.length >= 6 ||
        alreadyCasting.includes(actor.id)
      ) {
        return undefined;
      }
      const casters = [...alreadyCasting, actor.id];
      return {
        state: { ...state, bridgeIdols: { ...state.bridgeIdols, [bridge]: casters } },
        alerts: casters.length === 6 ? [callout("romeosBallad", { severity: "info" })] : [],
      };
    },
  },
  {
    id: "pronged-close-or-far",
    eventKind: "StartsUsing",
    match: { abilityId: ["A620", "A622"], source: "Tower Progenitrix" },
    request: ({ world }) => requestPositions(world, world.player.id),
    postRun: ({ event, query, world }) => {
      const bridge = bridgeOf(world, query, world.player.id);
      const apart = event.abilityId === "A620";
      const distance = apart ? "apart" : "together";
      if (bridge === null) {
        return { alerts: [callout("detonate." + distance, { severity: "info" })] };
      }
      const row = (bridge === "north") === apart ? "top" : "bottom";
      return {
        alerts: [
          callout("detonate." + distance + "." + row, {
            severity: world.player.isRole("tank") ? "alert" : "info",
          }),
        ],
      };
    },
  },
  {
    id: "pronged-arcane-spear-last",
    eventKind: "StartsUsing",
    match: { abilityId: "A6F4", source: "Trap" },
    suppressMs: 1000,
    alert: callout("arcaneSpearCharge"),
  },
  {
    id: "pronged-bombshell-drop",
    eventKind: "StartsUsing",
    match: { abilityId: ["A626", "A627"], source: ["Tower Progenitrix", "Tower Progenitor"] },
    suppressMs: 1000,
    postRun: ({ world }) => ({
      alerts: [callout(world.player.isRole("tank") ? "bombshellPull" : "bombshellKill")],
    }),
  },
  {
    id: "pronged-punishing-pounce",
    eventKind: "headMarker",
    match: {
      markerId: "0064",
      phase: ["pronged-passage/opening", "pronged-passage/twins", "pronged-passage/rotation"],
    },
    request: ({ event, world }) =>
      world.player.matches(event.targetId)
        ? undefined
        : requestPositions(world, event.targetId, world.player.id),
    postRun: ({ event, query, world }) => {
      const target = bridgeOf(world, query, event.targetId);
      const player = bridgeOf(world, query, world.player.id);
      if (!world.player.matches(event.targetId) && (target === null || target !== player)) {
        return undefined;
      }
      return {
        alerts: [
          callout("global.stackOnPlayer", { severity: "info", values: { player: event.target } }),
        ],
      };
    },
  },
] satisfies EncounterTriggers<State>;

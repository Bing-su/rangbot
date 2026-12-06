import { actionExecutionKey, callout } from "$src/content/api";

import type { Trigger } from "./settings";
import { athena, markerId, pallas } from "./state";

export const tankCleaves = [
  {
    id: "glaukopis-first",
    eventKind: "StartsUsing",
    match: { abilityId: "82FC", source: athena },
    postRun: ({ state, event, world }) => {
      const target = world.actor(event.targetId).id;
      let alert = callout("global.avoidTankCleaves", { severity: "info" });
      if (world.player.matches(target)) {
        alert = callout("global.tankCleaveOnYou");
      } else if (world.player.isRole("tank")) {
        alert = callout("global.tankSwap");
      } else if (world.player.isRole("healer") || world.player.isJob("BLU")) {
        alert = callout("tankBusterCleaves");
      }
      return {
        state: {
          ...state,
          glaukopis: target === undefined ? null : { id: target, second: null },
        },
        alerts: [alert],
      };
    },
  },
  {
    id: "glaukopis-second",
    eventKind: "ActionEffect",
    match: { abilityId: "82FD", source: athena },
    condition: ({ state }) => state.glaukopis !== null,
    updateState: ({ state, event, world }) => {
      const { glaukopis } = state;
      if (glaukopis === null) {
        return state;
      }
      const action = actionExecutionKey(event);
      const { second } = glaukopis;
      if (second !== null && second.action !== action) {
        return state;
      }
      const target = world.actor(event.targetId).id;
      const indices = second?.targetIndices ?? [];
      const newTarget =
        target !== undefined &&
        event.targetIndex < event.targetCount &&
        !indices.includes(event.targetIndex);
      return {
        ...state,
        glaukopis: {
          ...glaukopis,
          second: {
            action,
            targetCount: Math.max(second?.targetCount ?? 0, event.targetCount),
            targetIndices: newTarget ? [...indices, event.targetIndex] : indices,
            hitFirstTank: second?.hitFirstTank === true || target === glaukopis.id,
          },
        },
      };
    },
  },
  {
    id: "glaukopis-swap",
    eventKind: "ActionEffect",
    match: { abilityId: "82FD", source: athena },
    condition: ({ state }) => state.glaukopis !== null,
    suppressMs: 1000,
    delayMs: 100,
    task: { policy: "keepPending", cancelOn: { triggerId: "glaukopis-first" } },
    postRun: ({ state, world }) => {
      const { glaukopis } = state;
      if (glaukopis === null) {
        return {};
      }
      const maySwap = world.player.isRole("tank") || world.player.isJob("BLU");
      const { second } = glaukopis;
      // A hit on the first tank may be on a missing row, so only a complete batch proves a swap.
      const firstTankMissed =
        second !== null &&
        second.targetCount > 0 &&
        second.targetIndices.length === second.targetCount &&
        !second.hitFirstTank;
      const swap = maySwap && world.player.matches(glaukopis.id) && firstTankMissed;
      return {
        state: { ...state, glaukopis: null },
        alerts: swap ? [callout("global.tankSwap")] : [],
      };
    },
  },
  {
    id: "palladian-grasp-target",
    eventKind: "headMarker",
    condition: ({ state, event }) => markerId(state, event.markerId) === 0x01d4,
    updateState: ({ state, event, world }) => ({
      ...state,
      graspTarget: world.actor(event.targetId).id ?? null,
    }),
  },
  {
    id: "palladian-grasp",
    eventKind: "StartsUsing",
    match: { abilityId: "831A", source: pallas },
    postRun: ({ state, world }) => {
      const supportedRole =
        world.player.isRole("tank") || world.player.isRole("healer") || world.player.isJob("BLU");
      let alert = callout("global.avoidTankCleaves", { severity: "info" });
      if (state.graspTarget !== null && world.player.matches(state.graspTarget)) {
        alert = callout("tankBusterCleavesOnYou");
      } else if (supportedRole) {
        alert = callout("tankBusterCleaves");
      }
      return { state: { ...state, graspTarget: null }, alerts: [alert] };
    },
  },
] satisfies readonly Trigger[];

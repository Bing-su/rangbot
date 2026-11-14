import { type EncounterTriggers, callout, produce } from "$src/content/api";

import type { State } from "./state";

export const fulminousField = [
  {
    id: "fulminous-field",
    eventKind: "ActionEffect",
    match: { abilityId: "98D3", source: "Wicked Thunder" },
    alert: callout("fieldDodge", { severity: "info" }),
  },
  {
    id: "field-spread",
    eventKind: "ActionEffect",
    match: { abilityId: ["90FE", "98CD"], source: "Wicked Thunder" },
    suppressMs: 1000,
    postRun: ({ state, event }) => {
      if (event.abilityId !== "90FE" && state.fieldHits === 0) {
        return { diagnostic: "insufficientEvidence" };
      }
      const fieldHits = event.abilityId === "90FE" ? 1 : state.fieldHits + 1;
      return {
        state: { ...state, fieldHits },
        alerts: fieldHits === 3 ? [callout("global.spread", { severity: "info" })] : [],
      };
    },
  },
  {
    id: "conduction-collect",
    eventKind: "ActionEffect",
    match: { abilityId: "98CE", source: "Wicked Thunder" },
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      const sourceId = world.actor(event.sourceId).id;
      if (id === undefined || sourceId === undefined) {
        return state;
      }
      return produce(state, (draft) => {
        if (!draft.conductionTargets.includes(id)) {
          draft.conductionTargets.push(id);
        }
        const key = `${sourceId}:${event.actionSequence}`;
        draft.conductionPackets[key] ??= {
          sourceId,
          count: event.targetCount,
          indices: [],
        };
        const packet = draft.conductionPackets[key];
        if (packet.count !== event.targetCount || event.targetIndex >= event.targetCount) {
          packet.count = 0;
        }
        if (!packet.indices.includes(event.targetIndex)) {
          packet.indices.push(event.targetIndex);
        }
      });
    },
  },
  {
    id: "forked-fissures",
    eventKind: "ActionEffect",
    match: { abilityId: "98CE", source: "Wicked Thunder" },
    delayMs: 200,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      const next = { ...state, conductionTargets: [], conductionPackets: {} };
      const behind = state.conductionTargets.some((id) => world.player.matches(id));
      const packets = Object.values(state.conductionPackets);
      // Four helpers attack; collateral hits can make the victim count exceed four.
      const complete =
        packets.length === 4 &&
        new Set(packets.map(({ sourceId }) => sourceId)).size === 4 &&
        packets.every(({ count, indices }) => count > 0 && indices.length === count);
      if (world.player.id === undefined || (!behind && !complete)) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      return {
        state: next,
        alerts: [callout(behind ? "fieldBehind" : "fieldFront")],
      };
    },
  },
] satisfies EncounterTriggers<State>;

import { type EncounterTriggers, callout } from "$src/content/api";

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
      if (id === undefined || state.conductionTargets.includes(id)) {
        return state;
      }
      return { ...state, conductionTargets: [...state.conductionTargets, id] };
    },
  },
  {
    id: "forked-fissures",
    eventKind: "ActionEffect",
    match: { abilityId: "98CE", source: "Wicked Thunder" },
    delayMs: 200,
    suppressMs: 1000,
    postRun: ({ state, world }) => {
      if (world.player.id === undefined) {
        return { state: { ...state, conductionTargets: [] }, diagnostic: "insufficientEvidence" };
      }
      const behind = state.conductionTargets.some((id) => world.player.matches(id));
      return {
        state: { ...state, conductionTargets: [] },
        alerts: [callout(behind ? "fieldBehind" : "fieldFront")],
      };
    },
  },
] satisfies EncounterTriggers<State>;

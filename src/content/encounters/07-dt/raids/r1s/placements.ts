import type { EncounterTriggers, RuleContext } from "$src/content/api";

import type { State } from "./leaps";

function clearPlacement({
  state,
  event,
}: RuleContext<"AddedCombatant" | "RemovedCombatant" | "CombatantMemory", State>) {
  const id = event.id.toUpperCase();
  if (!(id in state.placements)) {
    return state;
  }
  const { [id]: _removed, ...placements } = state.placements;
  return { ...state, placements };
}

export const placements = [
  {
    id: "teleport-placement",
    eventKind: "ActorSetPos",
    condition: ({ event }) => /^4[0-9A-F]{7}$/i.test(event.id),
    // These mechanics remember a teleport, not the actor's current moving position.
    updateState: ({ state, event }) => ({
      ...state,
      placements: { ...state.placements, [event.id.toUpperCase()]: { x: event.x, y: event.y } },
    }),
  },
  { id: "placement-added", eventKind: "AddedCombatant", updateState: clearPlacement },
  { id: "placement-removed", eventKind: "RemovedCombatant", updateState: clearPlacement },
  {
    id: "placement-memory-lifecycle",
    eventKind: "CombatantMemory",
    condition: ({ event }) => event.change === "Add" || event.change === "Remove",
    updateState: clearPlacement,
  },
] satisfies EncounterTriggers<State>;

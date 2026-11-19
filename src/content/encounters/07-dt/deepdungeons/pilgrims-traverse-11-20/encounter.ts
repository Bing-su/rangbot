import {
  type Direction8,
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
} from "$src/content/api";

const boss = "Forgiven Emulation";
const feet: Readonly<Partial<Record<string, Direction8>>> = {
  "395": "NE",
  "396": "NW",
  "397": "SE",
  "398": "SW",
};

type State = { footOrder: Direction8[] };

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-pilgrims-traverse-11-20",
  zoneId: "502",
  initialState: (): State => ({ footOrder: [] }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "touchdown",
      eventKind: "GainsEffect",
      match: { effectId: "808", target: boss },
      postRun: ({ event, state }) => {
        const direction = feet[event.count];
        if (direction === undefined || state.footOrder.includes(direction)) {
          return {};
        }
        const footOrder = [...state.footOrder, direction];
        const stateAfter = { ...state, footOrder };
        const first = footOrder[0];
        if (footOrder.length < 4 || first === undefined) {
          return { state: stateAfter };
        }
        return {
          state: stateAfter,
          alerts: [callout("touchdown", { severity: "info", values: { first, last: direction } })],
        };
      },
    },
    {
      id: "touchdown-cleanup",
      eventKind: "ActionEffect",
      match: { abilityId: "A9BF", source: boss },
      updateState: () => ({ footOrder: [] }),
    },
    {
      id: "bare-root-planting",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      condition: isYou,
      alert: callout("seedOnYou"),
    },
  ],
} satisfies EncounterDefinition<State>);

import { type EncounterDefinition, defineEncounter } from "$src/content/api";
import { callout } from "$src/content/global/responses";

type Direction = "L" | "R";
type State = { safe: Direction[] };

// Retain only observed directions; a partial join must not invent a three-step sequence.
export const encounter = defineEncounter({
  id: "dt-hunt-rrax",
  zoneId: "4A5",
  initialState: (): State => ({ safe: [] }),
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    {
      id: "laughing-leap",
      eventKind: "StartsUsing",
      match: { abilityId: "91FC", source: "Rrax Yity'a" },
      alert: callout("awayFromFront"),
    },
    {
      id: "left",
      eventKind: "StartsUsing",
      match: { abilityId: ["912C", "912E"], source: "Rrax Yity'a" },
      updateState: ({ state }) => ({ safe: [...state.safe, "L"] }),
      alert: callout("left"),
    },
    {
      id: "right",
      eventKind: "StartsUsing",
      match: { abilityId: ["912D", "912F"], source: "Rrax Yity'a" },
      updateState: ({ state }) => ({ safe: [...state.safe, "R"] }),
      alert: callout("right"),
    },
    {
      id: "sequence",
      eventKind: "StartsUsing",
      match: { abilityId: "9132", source: "Rrax Yity'a" },

      postRun: ({ state }) => ({
        state: { safe: [] },
        alerts: [
          callout(state.safe.length === 3 ? `sequence${state.safe.join("")}` : "unknown", {
            durationMs: 11_500,
          }),
        ],
        diagnostic: state.safe.length === 3 ? undefined : "insufficientEvidence",
      }),
    },
  ],
} satisfies EncounterDefinition<State>);

import type { EncounterDefinition } from "$src/content/authoring";

type Direction = "L" | "R";
type State = { safe: Direction[] };

// Retain only observed directions; a partial join must not invent a three-step sequence.
export const encounter = {
  id: "dt-hunt-rrax",
  zoneId: "4A5",
  initialState: (): State => ({ safe: [] }),
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    {
      id: "left",
      eventKind: "StartsUsing",
      match: { abilityId: ["912C", "912E"] },
      updateState: ({ state }) => ({ safe: [...state.safe, "L"] }),
      alert: { messageKey: "left" },
    },
    {
      id: "right",
      eventKind: "StartsUsing",
      match: { abilityId: ["912D", "912F"] },
      updateState: ({ state }) => ({ safe: [...state.safe, "R"] }),
      alert: { messageKey: "right" },
    },
    {
      id: "sequence",
      eventKind: "StartsUsing",
      match: { abilityId: "9132" },

      postRun: ({ state }) => ({
        state: { safe: [] },
        alerts: [
          {
            messageKey: state.safe.length === 3 ? `sequence${state.safe.join("")}` : "unknown",
            durationMs: 11_500,
          },
        ],
        diagnostic: state.safe.length === 3 ? undefined : "insufficientEvidence",
      }),
    },
  ],
} satisfies EncounterDefinition<State>;

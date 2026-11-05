import type { EncounterDefinition } from "$src/content/authoring";

type State = { safe: "cardinals" | "intercards" | null };

// Casts and effects on the same mark contribute to one stored-attack decision.
export const encounter = {
  id: "dt-hunt-heshuala",
  zoneId: "4A7",
  initialState: (): State => ({ safe: null }),
  rootActor: (event) =>
    event.kind === "GainsEffect" || event.kind === "LosesEffect" ? event.targetId : undefined,
  triggers: [
    {
      id: "stored",
      eventKind: "GainsEffect",
      match: { effectId: ["F89", "F8A"] },
      updateState: ({ event }) => ({
        safe: event.effectId === "F89" ? "intercards" : "cardinals",
      }),
      outputMessages: ["laterCardinals", "laterIntercards"],
      postRun: ({ state }) => ({
        alerts: [
          {
            messageKey: state.safe === "cardinals" ? "laterCardinals" : "laterIntercards",
            severity: "info",
          },
        ],
      }),
    },
    {
      id: "release",
      eventKind: "LosesEffect",
      match: { effectId: "F8B" },
      outputMessages: ["cardinals", "intercards"],
      postRun: ({ state }) =>
        state.safe === null
          ? { diagnostic: "insufficientEvidence" }
          : {
              state: { safe: null },
              alerts: [{ messageKey: state.safe }],
            },
    },
  ],
} satisfies EncounterDefinition<State>;

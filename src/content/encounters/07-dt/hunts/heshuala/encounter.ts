import { type EncounterDefinition, defineEncounter } from "$src/content/api";
import { callout, responses } from "$src/content/global/responses";

type State = { safe: "cardinals" | "intercards" | null };

// Casts and effects on the same mark contribute to one stored-attack decision.
export const encounter = defineEncounter({
  id: "dt-hunt-heshuala",
  zoneId: "4A7",
  initialState: (): State => ({ safe: null }),
  rootActor: (event) => {
    if (event.kind === "StartsUsing") {
      return event.sourceId;
    }
    return event.kind === "GainsEffect" || event.kind === "LosesEffect"
      ? event.targetId
      : undefined;
  },
  triggers: [
    {
      id: "electrical-overload",
      eventKind: "StartsUsing",
      match: { abilityId: "98C1", source: "Heshuala" },
      response: responses.aoe(),
    },
    {
      id: "stored",
      eventKind: "GainsEffect",
      match: { effectId: ["F89", "F8A"], target: "Heshuala" },
      updateState: ({ event }) => ({
        safe: event.effectId === "F89" ? "intercards" : "cardinals",
      }),

      postRun: ({ state }) => ({
        alerts: [
          callout(state.safe === "cardinals" ? "laterCardinals" : "laterIntercards", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "release",
      eventKind: "LosesEffect",
      match: { effectId: "F8B", target: "Heshuala" },

      postRun: ({ state }) =>
        state.safe === null
          ? { diagnostic: "insufficientEvidence" }
          : {
              state: { safe: null },
              alerts: [callout(state.safe)],
            },
    },
  ],
} satisfies EncounterDefinition<State>);

import { type EncounterDefinition, callout, defineEncounter } from "$src/content/api";

type Safe = "out" | "in" | "cardinals";
type State = { safe: readonly Safe[] };
const boss = "Sally the Sweeper";
const models: Readonly<Partial<Record<string, Safe>>> = {
  "9636": "out",
  "9637": "in",
  "9638": "cardinals",
};

export const encounter = defineEncounter({
  id: "dt-hunt-sally",
  zoneId: "4A8",
  initialState: (): State => ({ safe: [] }),
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  triggers: [
    {
      id: "collect-model",
      eventKind: "StartsUsing",
      match: { abilityId: ["9636", "9637", "9638"], source: boss },
      updateState: ({ state, event }) => {
        const safe = models[event.abilityId];
        // A fourth observation invalidates the sequence. More casts cannot repair it.
        return safe === undefined || state.safe.length >= 4
          ? state
          : { safe: [...state.safe, safe] };
      },
    },
    {
      id: "execute-models",
      eventKind: "StartsUsing",
      match: { abilityId: ["9639", "963A", "963B", "963C"], source: boss },
      postRun: ({ state, event }) => {
        const [start, middle, end] = state.safe;
        if (
          state.safe.length !== 3 ||
          start === undefined ||
          middle === undefined ||
          end === undefined
        ) {
          return { state: { safe: [] }, diagnostic: "insufficientEvidence" };
        }
        const reverse = event.abilityId === "963B" || event.abilityId === "963C";
        return {
          state: { safe: [] },
          alerts: [
            callout("modelSequence", {
              severity: "info",
              durationMs: 12000,
              values: {
                first: reverse ? end : start,
                second: middle,
                third: reverse ? start : end,
              },
            }),
          ],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>);

import type { EncounterDefinition } from "$src/content/authoring";

type Safe = "under" | "out" | "behind" | "intercards";
type State = { safe: Safe[] };
const forecasts: Readonly<Record<string, readonly Safe[]>> = {
    "425E": ["under", "out", "intercards"],
    "425F": ["out", "behind", "under"],
    "4260": ["intercards", "out", "behind"],
    "4261": ["behind", "under", "out"],
  },
  changes: Readonly<Record<string, Partial<Record<Safe, Safe>>>> = {
    "428A": { intercards: "under" },
    "428B": { behind: "intercards" },
    "428C": { under: "out" },
    "428D": { out: "behind" },
  },
  directions: readonly Safe[] = ["under", "out", "behind", "intercards"],
  sequenceKeys = directions.flatMap((first) =>
    directions.flatMap((second) =>
      directions.map((third) => `sequence_${first}_${second}_${third}`),
    ),
  );

// Yells revise retained observations, independently of player combat and the clock.
export const encounter = {
  id: "dt-hunt-forecaster",
  zoneId: "4A8",
  initialState: (): State => ({ safe: [] }),
  rootActor: (event) => {
    if (event.kind === "NpcYell") {
      return event.npcId;
    }
    return event.kind === "StartsUsing" ? event.sourceId : undefined;
  },
  triggers: [
    {
      id: "forecast",
      eventKind: "NpcYell",
      match: { npcNameId: "347D", npcYellId: ["425E", "425F", "4260", "4261"] },
      updateState: ({ event }) => ({ safe: [...(forecasts[event.npcYellId] ?? [])] }),
    },
    {
      id: "change",
      eventKind: "NpcYell",
      match: { npcNameId: "347D", npcYellId: ["428A", "428B", "428C", "428D"] },
      updateState: ({ state, event }) => ({
        safe: state.safe.map((safe) => changes[event.npcYellId]?.[safe] ?? safe),
      }),
    },
    {
      id: "weather-channel",
      eventKind: "StartsUsing",
      match: { abilityId: ["967C", "967E", "9680", "9682"] },
      outputMessages: sequenceKeys,
      postRun: ({ state }) => ({
        state: { safe: [] },
        alerts:
          state.safe.length === 3
            ? [{ messageKey: `sequence_${state.safe.join("_")}`, durationMs: 11_000 }]
            : [],
        diagnostic: state.safe.length === 3 ? undefined : "insufficientEvidence",
      }),
    },
  ],
} satisfies EncounterDefinition<State>;

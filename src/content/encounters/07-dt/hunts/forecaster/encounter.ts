import { type EncounterDefinition, defineEncounter } from "$src/content/api";
import { callout } from "$src/content/global/responses";

type Safe = "under" | "out" | "behind" | "intercards";
type State = { safe: Safe[] };
const forecasts = new Map<string, readonly Safe[]>([
    ["425E", ["under", "out", "intercards"]],
    ["425F", ["out", "behind", "under"]],
    ["4260", ["intercards", "out", "behind"]],
    ["4261", ["behind", "under", "out"]],
  ]),
  changes = new Map<string, Partial<Record<Safe, Safe>>>([
    ["428A", { intercards: "under" }],
    ["428B", { behind: "intercards" }],
    ["428C", { under: "out" }],
    ["428D", { out: "behind" }],
  ]);

// Yells revise retained observations, independently of player combat and the clock.
export const encounter = defineEncounter({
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
      id: "wildfire",
      eventKind: "StartsUsing",
      match: { abilityId: "9684", source: "The Forecaster" },
      alert: callout("global.getUnder"),
    },
    {
      id: "hyperelectricity",
      eventKind: "StartsUsing",
      match: { abilityId: "9685", source: "The Forecaster" },
      alert: callout("outOfMelee"),
    },
    {
      id: "gale-force-winds",
      eventKind: "StartsUsing",
      match: { abilityId: "9686", source: "The Forecaster" },
      alert: callout("global.getBehind"),
    },
    {
      id: "blizzard",
      eventKind: "StartsUsing",
      match: { abilityId: "9687", source: "The Forecaster" },
      alert: callout("global.intercards"),
    },
    {
      id: "forecast",
      eventKind: "NpcYell",
      match: { npcNameId: "347D", npcYellId: ["425E", "425F", "4260", "4261"] },
      updateState: ({ event }) => ({ safe: [...(forecasts.get(event.npcYellId) ?? [])] }),
    },
    {
      id: "change",
      eventKind: "NpcYell",
      match: { npcNameId: "347D", npcYellId: ["428A", "428B", "428C", "428D"] },
      updateState: ({ state, event }) => ({
        safe: state.safe.map((safe) => changes.get(event.npcYellId)?.[safe] ?? safe),
      }),
    },
    {
      id: "weather-channel",
      eventKind: "StartsUsing",
      match: { abilityId: ["967C", "967E", "9680", "9682"], source: "The Forecaster" },

      postRun: ({ state }) => {
        const [first, second, third] = state.safe;
        if (
          state.safe.length !== 3 ||
          first === undefined ||
          second === undefined ||
          third === undefined
        ) {
          return { state: { safe: [] }, diagnostic: "insufficientEvidence" };
        }
        return {
          state: { safe: [] },
          alerts: [callout("sequence", { durationMs: 11000, values: { first, second, third } })],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>);

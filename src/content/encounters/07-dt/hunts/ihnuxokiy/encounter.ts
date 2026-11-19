import { type EncounterDefinition, callout, defineEncounter, isYou } from "$src/content/api";

type State = { stock: "in" | "out" | null; side: "left" | "right" | null };
const boss = "Ihnuxokiy";
const wholeSeconds = (durationMs: number) => Math.floor(durationMs / 1000) * 1000;

export const encounter = defineEncounter({
  id: "dt-hunt-ihnuxokiy",
  zoneId: "4A4",
  initialState: (): State => ({ stock: null, side: null }),
  rootActor: (event) =>
    event.kind === "StartsUsing" || event.kind === "Ability" || event.kind === "NetworkAOEAbility"
      ? event.sourceId
      : undefined,
  triggers: [
    {
      id: "smog-first",
      eventKind: "StartsUsing",
      match: { abilityId: "9B5D", source: boss },
      alert: callout("global.getBehind", { durationMs: 8000 }),
    },
    {
      id: "stock",
      eventKind: "ActionEffect",
      match: { abilityId: ["9B62", "9B63"], source: boss },
      updateState: ({ state, event }) => ({
        ...state,
        stock: event.abilityId === "9B62" ? "out" : "in",
      }),
    },
    {
      id: "forward-or-back-march",
      eventKind: "GainsEffect",
      match: { effectId: ["871", "872"] },
      condition: isYou,
      delayMs: 200,
      postRun: ({ state, event }) => ({
        alerts: [
          callout("marchSequence", {
            severity: "info",
            durationMs: Math.max(0, wholeSeconds(event.durationMs) - 200),
            values: {
              first: event.effectId === "871" ? "forward" : "backward",
              second: state.side ?? "unknown",
            },
          }),
        ],
      }),
    },
    {
      id: "side-march",
      eventKind: "GainsEffect",
      match: { effectId: ["873", "874"] },
      condition: isYou,
      updateState: ({ state, event }) => ({
        ...state,
        side: event.effectId === "873" ? "left" : "right",
      }),
      delayMs: ({ event }) => Math.max(0, wholeSeconds(event.durationMs) - 4000),
      postRun: ({ state, event }) => {
        const side = event.effectId === "873" ? "left" : "right";
        return {
          state: state.side === side ? { ...state, side: null } : state,
          alerts: [callout("marchSide", { severity: "info", durationMs: 4000, values: { side } })],
        };
      },
    },
    {
      id: "smog-with-stock",
      eventKind: "StartsUsing",
      match: { abilityId: "9B94", source: boss },
      delayMs: 2000,
      postRun: ({ state }) => ({
        state: { ...state, stock: null },
        alerts: [
          callout("smogSequence", {
            durationMs: 10500,
            values: { stock: state.stock ?? "unknown" },
          }),
        ],
        diagnostic: state.stock === null ? "insufficientEvidence" : undefined,
      }),
    },
  ],
} satisfies EncounterDefinition<State>);

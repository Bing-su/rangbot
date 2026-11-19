import {
  type EncounterDefinition,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

const boss = "Urna Variabilis";
type Polarity = "positive" | "negative";
type State = { charge: Polarity | null };
const magneticCasts: Readonly<Record<string, { charge: Polarity; move: "in" | "out" }>> = {
  "98C5": { charge: "positive", move: "out" },
  "98C7": { charge: "negative", move: "out" },
  "98C6": { charge: "positive", move: "in" },
  "98C8": { charge: "negative", move: "in" },
};

export const encounter = defineEncounter({
  id: "dt-hunt-urna-variabilis",
  zoneId: "4A7",
  initialState: (): State => ({ charge: null }),
  rootActor: (event) =>
    event.kind === "StartsUsing" || event.kind === "GainsEffect" ? event.sourceId : undefined,
  triggers: [
    {
      id: "proximity-plasma",
      eventKind: "StartsUsing",
      match: { abilityId: "98C2", source: boss },
      alert: callout("global.getOut", { severity: "info" }),
    },
    {
      id: "ring-lightning",
      eventKind: "StartsUsing",
      match: { abilityId: "98C3", source: boss },
      alert: callout("global.getIn", { severity: "info" }),
    },
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["98C4", "98CC"], source: boss },
      response: responses.aoe(),
    },
    {
      id: "thunderous-shower",
      eventKind: "StartsUsing",
      match: { abilityId: "98CB", source: boss },
      response: responses.stack(),
    },
    {
      id: "magnetron-charge",
      eventKind: "GainsEffect",
      match: { effectId: ["FE7", "FE8"], source: boss },
      condition: isYou,
      updateState: ({ event }) => ({
        charge: event.effectId === "FE7" ? "positive" : "negative",
      }),
    },
    {
      id: "magnetic-cleave",
      eventKind: "StartsUsing",
      match: { abilityId: ["98C5", "98C7", "98C6", "98C8"], source: boss },
      postRun: ({ state, event }) => {
        const cast = magneticCasts[event.abilityId];
        if (cast === undefined) {
          return {};
        }
        const { charge, move } = cast;
        if (state.charge === null) {
          return { alerts: [callout(`move.${move}`, { durationMs: 8000 })] };
        }
        return {
          state: { charge: null },
          alerts: [
            callout("magneticCleave", {
              durationMs: 8000,
              values: { magnet: charge === state.charge ? "repel" : "attract", move },
            }),
          ],
        };
      },
    },
  ],
} satisfies EncounterDefinition<State>);

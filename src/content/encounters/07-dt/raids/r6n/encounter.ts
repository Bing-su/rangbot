import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

type State = { firstColorRiotTarget: string | null };

const boss = "Sugar Riot";

export const encounter = defineEncounter({
  id: "dt-raid-r6n",
  zoneId: "4EA",
  initialState: () => ({ firstColorRiotTarget: null }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "mousse-mural",
      eventKind: "StartsUsing",
      match: { abilityId: "A66F", source: boss },
      response: responses.aoe(),
    },
    {
      id: "pudding-party",
      eventKind: "headMarker",
      match: { markerId: "0131" },
      response: responses.stack(),
    },
    {
      id: "color-riot",
      eventKind: "headMarker",
      match: { markerId: "0156" },
      postRun: ({ event, state, world }) => {
        const first = state.firstColorRiotTarget;
        if (first === null) {
          return { state: { firstColorRiotTarget: event.targetId } };
        }
        const targeted = world.player.matches(first) || world.player.matches(event.targetId);
        return {
          state: { firstColorRiotTarget: null },
          alerts: [
            callout(targeted ? "global.tankCleaveOnYou" : "global.avoidTankCleave", {
              severity: "info",
            }),
          ],
        };
      },
    },
    {
      id: "mousse-touch-up",
      eventKind: "StartsUsing",
      match: { abilityId: "A675", source: boss },
      suppressMs: 5000,
      response: responses.spread(),
    },
    {
      id: "taste-of-fire",
      eventKind: "StartsUsing",
      match: { abilityId: ["A65B", "A65C"], source: boss },
      suppressMs: 5000,
      alert: callout("waterStacks", { severity: "info" }),
    },
    {
      id: "taste-of-thunder",
      eventKind: "StartsUsing",
      match: { abilityId: "A65E", source: boss },
      suppressMs: 5000,
      alert: callout("landSpread", { severity: "info" }),
    },
  ],
} satisfies EncounterDefinition<State>);

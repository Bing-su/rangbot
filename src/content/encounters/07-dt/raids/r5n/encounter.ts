import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

type State = { firstDeepCutTarget: string | null };

export const encounter = defineEncounter({
  id: "dt-raid-r5n",
  zoneId: "4E8",
  initialState: () => ({ firstDeepCutTarget: null }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "hustle-west",
      eventKind: "StartsUsing",
      match: { abilityId: "A6C9", source: "Dancing Green" },
      alert: callout("west", { severity: "info" }),
    },
    {
      id: "hustle-east",
      eventKind: "StartsUsing",
      match: { abilityId: "A6CA", source: "Dancing Green" },
      alert: callout("east", { severity: "info" }),
    },
    {
      id: "deep-cut",
      eventKind: "headMarker",
      match: { markerId: "01D7" },
      postRun: ({ event, state, world }) => {
        const first = state.firstDeepCutTarget;
        if (first === null) {
          return { state: { firstDeepCutTarget: event.targetId } };
        }
        const targeted = world.player.matches(first) || world.player.matches(event.targetId);
        return {
          state: { firstDeepCutTarget: null },
          alerts: [
            callout(targeted ? "global.tankCleaveOnYou" : "global.avoidTankCleave", {
              severity: "info",
            }),
          ],
        };
      },
    },
    {
      id: "full-beat",
      eventKind: "StartsUsing",
      match: { abilityId: "A6FF", source: "Dancing Green" },
      response: responses.stack(),
    },
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["A6F9", "A6C8"], source: "Dancing Green" },
      response: responses.aoe(),
    },
    {
      id: "eighth-beats",
      eventKind: "StartsUsing",
      match: { abilityId: ["A702", "A703"], source: "Dancing Green" },
      suppressMs: 5000,
      response: responses.spread(),
    },
  ],
} satisfies EncounterDefinition<State>);

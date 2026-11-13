import {
  type EncounterDefinition,
  type EncounterTriggers,
  callout,
  responses,
} from "$src/content/api";

import { dances } from "./dances";
import { debuffs } from "./debuffs";
import type { State } from "./state";

const boss = "Dancing Green";
const twists = [
  { ids: ["A728", "A729", "A72A", "A4DB"], hits: 2, direction: "W" },
  { ids: ["A72B", "A72C", "A72D", "A4DC"], hits: 2, direction: "E" },
  { ids: ["A730", "A731", "A732", "A4DD"], hits: 3, direction: "W" },
  { ids: ["A733", "A734", "A735", "A4DE"], hits: 3, direction: "E" },
  { ids: ["A739", "A73A", "A73B", "A4DF"], hits: 4, direction: "W" },
  { ids: ["A73C", "A73D", "A73E", "A4E0"], hits: 4, direction: "E" },
] as const;

export const encounter = {
  id: "dt-raid-r5s",
  zoneId: "4E9",
  initialState: () => ({
    firstDeepCut: null,
    record: null,
    disco: 0,
    alpha: 0,
    beta: 0,
    fever: [],
    hustle: [],
    hustleWave: 0,
  }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "deep-cut",
      eventKind: "headMarker",
      match: { markerId: "01D7" },
      postRun: ({ event, state, world }) => {
        if (state.firstDeepCut === null) {
          return { state: { ...state, firstDeepCut: event.targetId } };
        }
        const targeted =
          world.player.matches(state.firstDeepCut) || world.player.matches(event.targetId);
        return {
          state: { ...state, firstDeepCut: null },
          alerts: [
            callout(targeted ? "global.tankCleaveOnYou" : "global.avoidTankCleave", {
              severity: "info",
            }),
          ],
        };
      },
    },
    {
      id: "flip",
      eventKind: "StartsUsing",
      match: { abilityId: ["A780", "A781"], source: boss },
      postRun: ({ event, state }) => {
        const mechanic = event.abilityId === "A780" ? "roleGroup" : "lightParty";
        return {
          state: { ...state, record: mechanic },
          alerts: [callout(`stored.${mechanic}`, { severity: "info" })],
        };
      },
    },
    ...twists.map(({ ids, hits, direction }): EncounterTriggers<State>[number] => ({
      id: `snap-${hits}-${direction.toLowerCase()}`,
      eventKind: "StartsUsing",
      match: { abilityId: ids, source: boss },
      postRun: ({ state }) => ({
        state: { ...state, record: null },
        alerts: [
          callout(`twist.${state.record ?? "unknown"}`, {
            durationMs: 10000,
            values: { direction, hits },
          }),
        ],
      }),
    })),
    {
      id: "raidwide",
      eventKind: "StartsUsing",
      match: { abilityId: ["A723", "A770"], source: boss },
      response: responses.bigAoe(),
    },
    {
      id: "disco",
      eventKind: "StartsUsing",
      match: { abilityId: "A756", source: boss },
      response: responses.bigAoe(),
      postRun: ({ state }) => ({ state: { ...state, disco: state.disco + 1 } }),
    },
    {
      id: "inside-out",
      eventKind: "StartsUsing",
      match: { abilityId: "A77C", source: boss },
      alert: callout("insideOut", { durationMs: 8500 }),
    },
    {
      id: "outside-in",
      eventKind: "StartsUsing",
      match: { abilityId: "A77E", source: boss },
      alert: callout("outsideIn", { durationMs: 8500 }),
    },
    {
      id: "quarter-beats",
      eventKind: "StartsUsing",
      match: { abilityId: "A75B", source: boss },
      alert: callout("partner", { severity: "info" }),
    },
    {
      id: "eighth-beats",
      eventKind: "StartsUsing",
      match: { abilityId: "A75D", source: boss },
      response: responses.spread({ severity: "info" }),
    },
    ...debuffs,
    ...dances,
  ],
} satisfies EncounterDefinition<State>;

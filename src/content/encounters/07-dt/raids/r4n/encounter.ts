import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

import { blasts } from "./blasts";
import { cleaves } from "./cleaves";
import { witchHunt } from "./mechanics";
import { type State, initialState } from "./state";

export const encounter = defineEncounter({
  id: "dt-raid-r4n",
  zoneId: "4CF",
  initialState,
  triggers: [
    ...blasts,
    ...cleaves,
    {
      id: "stack",
      eventKind: "headMarker",
      match: { markerId: ["00A1", "013C"] },
      response: responses.stack(),
    },
    {
      id: "spread",
      eventKind: "headMarker",
      match: { markerId: "0159" },
      suppressMs: 5000,
      response: responses.spread(),
    },
    {
      id: "tankbuster",
      eventKind: "headMarker",
      match: { markerId: "01D7" },
      response: responses.tankBuster(),
    },
    {
      id: "wrath-of-zeus",
      eventKind: "StartsUsing",
      match: { abilityId: "92C7", source: "Wicked Thunder" },
      response: responses.aoe(),
    },
    {
      id: "left-roll",
      eventKind: "ActionEffect",
      match: { abilityId: "92AC", source: "Wicked Thunder" },
      alert: callout("west"),
    },
    {
      id: "right-roll",
      eventKind: "ActionEffect",
      match: { abilityId: "92AB", source: "Wicked Thunder" },
      alert: callout("east"),
    },
    {
      id: "witch-hunt",
      eventKind: "StartsUsingExtra",
      match: { id: "92B5" },
      postRun: ({ event, state, nowMs }) => {
        if (
          nowMs < state.witchUntilMs ||
          (Math.abs(event.x - 100) < 0.05 && Math.abs(event.y - 100) < 0.05)
        ) {
          return {};
        }
        const point = { x: event.x, y: event.y, atMs: nowMs };
        if (state.witchFirst === null || nowMs - state.witchFirst.atMs >= 15000) {
          return { state: { ...state, witchFirst: point } };
        }
        const pattern = witchHunt(state.witchFirst, point);
        if (pattern === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        return {
          state: { ...state, witchFirst: null, witchUntilMs: nowMs + 15000 },
          alerts: [
            callout(pattern.outToIn ? "outToIn" : "inToOut", {
              severity: "info",
              values: { dir: pattern.direction },
            }),
          ],
        };
      },
    },
    {
      id: "witch-hunt-reset",
      eventKind: "StartsUsing",
      match: { abilityId: "92B4", source: "Wicked Thunder" },
      updateState: ({ state }) => ({ ...state, witchFirst: null, witchUntilMs: 0 }),
    },
  ],
} satisfies EncounterDefinition<State>);

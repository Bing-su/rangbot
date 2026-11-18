import { type EncounterTriggers, callout } from "$src/content/api";

import { type State, eater, grief } from "./state";

const ball = ["AC41", "AC49"] as const;

function combo(
  blade: NonNullable<State["blade"]>,
  followup: NonNullable<State["followup"]>,
  bladeFirst: boolean,
) {
  const [first, second] = bladeFirst ? [blade, followup] : [followup, blade];
  return callout("combo", { durationMs: 8000, values: { first, second } });
}

export const comboTriggers = [
  {
    id: "blade",
    eventKind: "StartsUsing",
    match: { abilityId: ["AC46", "AC47", "AC4C", "AC4D"], source: eater },
    postRun: ({ event, state }) => {
      const { abilityId } = event;
      const blade = abilityId === "AC46" || abilityId === "AC4C" ? "sides" : "middle";
      const bladeFirst = abilityId === "AC46" || abilityId === "AC47";
      return {
        state: { ...state, blade },
        alerts: state.followup === null ? [] : [combo(blade, state.followup, bladeFirst)],
      };
    },
  },
  {
    id: "ball-or-chains",
    eventKind: "StartsUsing",
    match: { abilityId: [...ball, "AC44", "AC4B"], source: grief },
    postRun: ({ event, state }) => {
      const { abilityId } = event;
      const followup = abilityId === "AC41" || abilityId === "AC49" ? "ball" : "chains";
      const bladeFirst = abilityId === "AC49" || abilityId === "AC4B";
      return {
        state: { ...state, followup },
        alerts: state.blade === null ? [] : [combo(state.blade, followup, bladeFirst)],
      };
    },
  },
  {
    id: "ball-move",
    eventKind: "ActionEffect",
    match: { abilityId: ball, source: grief },
    alert: callout("global.move"),
  },
  {
    id: "combo-cleanup",
    eventKind: "ActionEffect",
    match: { abilityId: ["AC49", "AC4B", "AC4E"], source: [grief, eater] },
    suppressMs: 1000,
    updateState: ({ state }) => ({ ...state, blade: null, followup: null }),
  },
] satisfies EncounterTriggers<State>;

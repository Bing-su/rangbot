import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  onCast,
  responses,
} from "$src/content/api";

import { type State, source } from "./state";
import { topazTriggers } from "./topaz";

function mass({ state, world }: RuleContext<"StartsUsing", State>) {
  const target = state.victim;
  if (world.player.matches(target?.id ?? "")) {
    return { alerts: [callout("global.tankBusterOnYou")] };
  }
  if (world.player.isRole("tank")) {
    return { alerts: [callout("global.tankSwap", { severity: "alarm" })] };
  }
  return {
    alerts: [callout("global.tankBusterOnPlayer", { values: { player: target?.name ?? "???" } })],
  };
}

export const encounter = defineEncounter({
  id: "ew-raid-p5s",
  zoneId: "43A",
  initialState: (): State => ({
    victim: null,
    rubyOneStones: [],
    rubyOneDone: false,
    cluster: [],
    clusterAction: null,
    clawHitCount: 0,
  }),
  triggers: [
    {
      id: "record-boss-target",
      eventKind: "ActionEffect",
      match: { abilityId: "7A0E", source },
      updateState: ({ state, event }) => ({
        ...state,
        victim: { id: event.targetId, name: event.target || "???" },
      }),
    },
    {
      id: "provoke",
      eventKind: "ActionEffect",
      match: { abilityId: "1D6D", target: source },
      updateState: ({ state, event }) => ({
        ...state,
        victim: { id: event.sourceId, name: event.source || "???" },
      }),
    },
    onCast("raidwide", { abilityId: ["7720", "76F3"], source }, responses.aoe()),
    {
      id: "venomous-mass",
      eventKind: "StartsUsing",
      match: { abilityId: "771D", source },
      postRun: mass,
    },
    {
      id: "toxic-crunch",
      eventKind: "StartsUsing",
      match: { abilityId: "784A", source },
      postRun: ({ state, world }) => {
        const self = world.player.matches(state.victim?.id ?? "");
        if (!self && world.player.isRole("tank")) {
          return {};
        }
        return {
          alerts: [
            callout(self ? "global.tankBusterOnYou" : "global.tankBuster", { severity: "info" }),
          ],
        };
      },
    },
    {
      id: "double-rush",
      eventKind: "StartsUsing",
      match: { abilityId: "771B", source },
      delayMs: 3000,
      response: responses.knockback(),
    },
    onCast("venom-squall", { abilityId: "7716", source }, callout("squall", { durationMs: 5000 })),
    onCast("venom-surge", { abilityId: "7717", source }, callout("surge", { durationMs: 5000 })),
    onCast(
      "venom-pool",
      { abilityId: "79E2", source },
      callout("topazGroups", { severity: "info" }),
    ),
    onCast(
      "tail-to-claw",
      { abilityId: "7712", source },
      callout("frontThenBack", { durationMs: 5000 }),
    ),
    {
      id: "raging-tail",
      eventKind: "ActionExecution",
      match: { abilityId: "7A0C", source },
      alert: callout("moveBehind", { severity: "info" }),
    },
    {
      id: "claw-to-tail",
      eventKind: "StartsUsing",
      match: { abilityId: "770E", source },
      updateState: ({ state }) => ({ ...state, clawHitCount: 0 }),
      alert: callout("backThenFront", { durationMs: 5000 }),
    },
    {
      id: "raging-claw-move",
      eventKind: "ActionExecution",
      match: { abilityId: "7710", source },
      condition: ({ state }) => state.clawHitCount < 6,
      postRun: ({ state }) => {
        const clawHitCount = state.clawHitCount + 1;
        return {
          state: { ...state, clawHitCount },
          alerts: clawHitCount === 6 ? [callout("moveFront", { severity: "info" })] : [],
        };
      },
    },
    onCast("searing-ray", { abilityId: ["76D7", "76F7"], source }, callout("global.goFront")),
    onCast("raging-claw", { abilityId: "76FA", source }, responses.getBehind()),
    ...topazTriggers,
  ],
} satisfies EncounterDefinition<State>);

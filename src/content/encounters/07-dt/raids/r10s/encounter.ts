import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

import { snakingTriggers } from "./snaking";
import { type State, initialState } from "./state";
import { waveTriggers } from "./waves";

const observedPhases = new Map<string, State["phase"]>([
  ["B381", "snaking"],
  ["B5D4", "arenaSplit"],
  ["B5BF", "arenaSplit"],
  ["B5AE", "xtremeSnaking"],
]);
const phaseOrder: readonly State["phase"][] = ["one", "snaking", "arenaSplit", "xtremeSnaking"];

function observePhase({ event, state }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  const phase = observedPhases.get(event.abilityId);
  if (phase === undefined || phaseOrder.indexOf(phase) <= phaseOrder.indexOf(state.phase)) {
    return state;
  }
  return { ...state, phase };
}

export const encounter = defineEncounter({
  id: "dt-raid-r10s",
  zoneId: "52B",
  initialState,
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "phase-tracker",
      eventKind: "StartsUsing",
      match: { abilityId: ["B381", "B5D4", "B5AE"], source: "Red Hot" },
      updateState: observePhase,
    },
    {
      id: "phase-recovery",
      eventKind: "ActionEffect",
      match: { abilityId: ["B381", "B5BF", "B5AE"], source: "Red Hot" },
      updateState: observePhase,
    },
    {
      id: "divers-dare-collect",
      eventKind: "StartsUsing",
      match: { abilityId: ["B5B8", "B5B9"], source: ["Red Hot", "Deep Blue"] },
      updateState: ({ state }) => ({ ...state, dareCount: state.dareCount + 1 }),
    },
    {
      id: "divers-dare",
      eventKind: "StartsUsing",
      match: { abilityId: ["B5B8", "B5B9"], source: ["Red Hot", "Deep Blue"] },
      delayMs: 100,
      suppressMs: 1000,
      postRun: ({ state }) => ({
        state: { ...state, dareCount: 0 },
        alerts: [
          callout(state.dareCount === 1 ? "global.aoe" : "global.bigAoe", {
            severity: state.dareCount === 1 ? "info" : "alert",
          }),
        ],
      }),
    },
    ...snakingTriggers,
    ...waveTriggers,
    {
      id: "hot-impact",
      eventKind: "headMarker",
      match: { markerId: "0103" },
      response: responses.sharedTankBuster(),
    },
    {
      id: "flame-floater-order",
      eventKind: "GainsEffect",
      match: { effectId: ["BBC", "BBD", "BBE", "D7B"] },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [callout(`baitOrder${event.effectId}`, { severity: "info" })],
      }),
    },
    {
      id: "flame-floater-hot-aerial-move",
      eventKind: "GainsEffect",
      match: { effectId: "B79" },
      condition: isYou,
      alert: callout("moveAway", { severity: "info" }),
    },
    {
      id: "alley-oop-inferno-spread",
      eventKind: "headMarker",
      match: { markerId: "0294" },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      postRun: ({ state, world }) => {
        if (state.phase !== "xtremeSnaking") {
          return { alerts: [callout("global.spread", { severity: "info" })] };
        }
        const job = world.player.job();
        if (job.kind !== "available" || job.definition === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        const tank = world.player.isRole("tank");
        return {
          alerts: [
            callout(tank ? "finalSpreadBuster" : "finalSpreadStack", {
              severity: tank ? "info" : "alert",
            }),
          ],
        };
      },
    },
    {
      id: "cutback-blaze",
      eventKind: "StartsUsing",
      match: { abilityId: "B5C9", source: "Red Hot" },
      condition: ({ state }) => state.snakingDebuff !== "water",
      alert: callout("cutbackBlaze", { severity: "info" }),
    },
    {
      id: "pyrotation-stack",
      eventKind: "headMarker",
      match: { markerId: "029A" },
      postRun: ({ event, state, world }) => {
        const final = state.phase === "xtremeSnaking";
        if (final) {
          const job = world.player.job();
          if (job.kind !== "available" || job.definition === undefined) {
            return { diagnostic: "insufficientEvidence" };
          }
          if (world.player.isRole("tank")) {
            return {};
          }
        }
        let target = "Target";
        if (world.player.matches(event.targetId)) {
          target = "Self";
        } else if (event.target === "") {
          target = "Marker";
        }
        return {
          alerts: [
            callout(`pyrotation${final ? "Final" : ""}${target}`, {
              values: { player: event.target },
            }),
          ],
        };
      },
    },
    {
      id: "sickest-take-off-debuff",
      eventKind: "GainsEffect",
      match: { effectId: "808", count: ["3ED", "3EE", "3EF", "3F0"] },
      postRun: ({ event, state }) => {
        let key = "waterStack";
        if (event.count === "3ED") {
          key = "global.healerGroups";
        } else if (event.count === "3EE") {
          key = "global.spread";
        } else if (event.count === "3F0") {
          key = state.snakingDebuff === "fire" ? "avoidWaterPlayers" : "global.spread";
        }
        return { alerts: [callout(key, { severity: "info", durationMs: 9000 })] };
      },
    },
    {
      id: "alley-oop-first-hit",
      eventKind: "StartsUsing",
      match: { abilityId: ["B5E0", "B5DD"], source: "Deep Blue" },
      condition: ({ state }) => state.snakingDebuff !== "fire",
      postRun: ({ event, state }) => {
        let key = "proteanMove";
        if (state.phase === "arenaSplit") {
          key = event.abilityId === "B5E0" ? "splitReverse" : "splitDoubleDip";
        } else if (state.phase !== "snaking" && event.abilityId === "B5E0") {
          key = "proteanStay";
        }
        return {
          alerts: [
            callout(key, {
              severity: "info",
              durationMs: state.phase === "arenaSplit" ? 8000 : 3000,
            }),
          ],
        };
      },
    },
    {
      id: "alley-oop-second-hit",
      eventKind: "ActionEffect",
      match: { abilityId: ["B5E0", "B5DD"], source: "Deep Blue" },
      condition: ({ state }) => state.snakingDebuff !== "fire" && state.phase !== "arenaSplit",
      postRun: ({ event, state }) => ({
        alerts: [
          callout(state.phase === "snaking" || event.abilityId === "B5DD" ? "moveAway" : "stay", {
            severity: "info",
          }),
        ],
      }),
    },
    {
      id: "xtreme-spectacular",
      eventKind: "StartsUsing",
      match: { abilityId: "B5D9", source: "Red Hot" },
      delayMs: ({ event }) => event.castTimeMs,
      alert: callout("xtremeSpectacular"),
    },
    {
      id: "deep-impact",
      eventKind: "StartsUsing",
      match: { abilityId: "B5B7", source: "Deep Blue" },
      condition: ({ state }) => state.snakingDebuff !== "fire",
      postRun: ({ state, world }) => {
        const job = world.player.job();
        if (job.kind !== "available" || job.definition === undefined) {
          return { diagnostic: "insufficientEvidence" };
        }
        const tank = world.player.isRole("tank");
        if (!tank && state.phase === "xtremeSnaking") {
          return {};
        }
        return { alerts: [callout(tank ? "baitBlueBuster" : "beNearBlue", { severity: "info" })] };
      },
    },
    {
      id: "hot-aerial",
      eventKind: "StartsUsing",
      match: { abilityId: "B5C4", source: "Red Hot" },
      condition: ({ state }) => state.snakingDebuff === "fire",
      alert: callout("baitHotAerial", { severity: "info" }),
    },
    {
      id: "deep-aerial-tower",
      eventKind: "StartsUsing",
      match: { abilityId: "B5E3", source: "Deep Blue" },
      alert: callout("getTower", { severity: "info" }),
    },
    {
      id: "xtreme-wave-tethers",
      eventKind: "headMarker",
      match: { markerId: ["027C", "027B"] },
      condition: ({ event, world }) => world.player.matches(event.targetId),
      postRun: ({ event }) => ({
        alerts: [
          callout(event.markerId === "027C" ? "redTether" : "blueTether", { severity: "info" }),
        ],
      }),
    },
    {
      id: "flame-floater-split",
      eventKind: "StartsUsing",
      match: { abilityId: "B5D4", source: "Red Hot" },
      alert: callout("flameFloaterSplit"),
    },
  ],
} satisfies EncounterDefinition<State>);

import {
  type EncounterDefinition,
  beforeCastEnds,
  beforeEffectExpires,
  callout,
  defineEncounter,
  isYou,
} from "$src/content/api";

import { type PositionState, positionTriggers } from "./positions";

const grief = "Eminent Grief";
const eater = "Devoured Eater";
const ball = ["AC1D", "AC24"] as const;
const info = { severity: "info" } as const;

type Blade = "sides" | "middle";
type Followup = "ball" | "chains";

export type State = PositionState & { blade: Blade | null; followup: Followup | null };

function combo(blade: Blade, followup: Followup, bladeFirst: boolean) {
  const [first, second] = bladeFirst ? [blade, followup] : [followup, blade];
  return callout("combo", { durationMs: 9000, values: { first, second } });
}

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-the-final-verse",
  zoneId: ["50A", "535"],
  initialState: (): State => ({
    blade: null,
    followup: null,
    abyssalFrontBack: null,
    abyssalLeftRight: null,
    collectingExaflares: false,
    exaflares: [],
    firstWall: null,
    wallResolved: false,
  }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "boss-hp-difference",
      eventKind: "GainsEffect",
      match: { effectId: ["9F6", "105F"], target: [grief, eater] },
      suppressMs: 1000,
      alert: callout("bossHpDifference", { severity: "alarm" }),
    },
    {
      id: "petrification-hysteria",
      eventKind: "GainsEffect",
      match: { effectId: ["01", "128"] },
      postRun: ({ event }) => ({
        alerts: [
          callout("failedVengeance", {
            ...info,
            values: { effect: event.effect, target: event.target },
          }),
        ],
      }),
    },
    {
      id: "refresh-vengeance",
      eventKind: "GainsEffect",
      match: { effectId: ["11CF", "11D0"] },
      condition: isYou,
      task: { key: () => "vengeance", policy: "replace" },
      delayMs: beforeEffectExpires(10000),
      alert: callout("refreshVengeance", info),
    },
    {
      id: "blade-of-first-light",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC21", "AC22", "AC27", "AC28"], source: eater },
      postRun: ({ event, state }) => {
        const { abilityId } = event;
        const blade = abilityId === "AC21" || abilityId === "AC27" ? "sides" : "middle";
        const bladeFirst = abilityId === "AC21" || abilityId === "AC22";
        return {
          state: { ...state, blade },
          alerts: state.followup === null ? [] : [combo(blade, state.followup, bladeFirst)],
        };
      },
    },
    {
      id: "ball-of-fire-or-chains",
      eventKind: "StartsUsing",
      match: { abilityId: [...ball, "AC20", "AC26"], source: grief },
      postRun: ({ event, state }) => {
        const { abilityId } = event;
        const followup = abilityId === "AC1D" || abilityId === "AC24" ? "ball" : "chains";
        const bladeFirst = abilityId === "AC24" || abilityId === "AC26";
        return {
          state: { ...state, followup },
          alerts: state.blade === null ? [] : [combo(state.blade, followup, bladeFirst)],
        };
      },
    },
    {
      id: "ball-of-fire-move",
      eventKind: "ActionEffect",
      match: { abilityId: ball, source: grief },
      alert: callout("global.move"),
    },
    {
      id: "combo-cleanup",
      eventKind: "ActionEffect",
      match: { abilityId: ["AC29", "AC24", "AC26"], source: [grief, eater] },
      suppressMs: 1000,
      updateState: ({ state }) => ({ ...state, blade: null, followup: null }),
    },
    {
      id: "bounds-of-sin-move",
      eventKind: "ActionEffect",
      match: { abilityId: "AC32", source: eater },
      delayMs: 3000,
      alert: callout("global.move"),
    },
    {
      id: "spinelash-bait",
      eventKind: "headMarker",
      match: { markerId: "00EA" },
      condition: isYou,
      alert: callout("laserOnYou"),
    },
    {
      id: "spinelash",
      eventKind: "StartsUsing",
      match: { abilityId: "B03E", source: grief },
      alert: callout("avoidLaser", info),
    },
    {
      id: "vodoriga-minion",
      eventKind: "AddedCombatant",
      match: { npcNameId: "14039" },
      alert: callout("killExtraAdd", info),
    },
    {
      id: "light-drain-aether",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC38", "AC39"], source: grief },
      delayMs: (context) =>
        context.event.abilityId === "AC38" ? 0 : beforeCastEnds(5000)(context),
      alert: callout("getLight"),
    },
    {
      id: "dark-drain-aether",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC3A", "AC3C"], source: eater },
      delayMs: (context) =>
        context.event.abilityId === "AC3A" ? 0 : beforeCastEnds(4000)(context),
      alert: callout("getDark"),
    },
    ...positionTriggers,
  ],
} satisfies EncounterDefinition<State>);

import {
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  beforeCastEnds,
  beforeEffectExpires,
  callout,
  direction8,
  isCardinal,
  isYou,
  memoryNpcId,
  memoryPosition,
  responses,
} from "$src/content/api";

import {
  crystalPreview,
  crystalResolution,
  otherElement,
  shortElement,
  windDestination,
} from "./crystal-plan";
import { chaos, endKefkaPhase, exdeath, inP3 } from "./phase";
import { readDancingMadOptions } from "./settings";
import type { State } from "./state";

const center = { x: 100, y: 100 };
const crystalTypes: Readonly<Partial<Record<string, "fire" | "water" | "wind">>> = {
  "1EC03A": "fire",
  "1EC03B": "water",
  "1EC03C": "wind",
};

function isLocalInP3(context: RuleContext<"GainsEffect" | "LosesEffect", State>): boolean {
  return inP3(context) && isYou(context);
}

function isWindCrystal({ event, state }: RuleContext<"CombatantMemory", State>): boolean {
  return inP3({ state }) && event.change === "Add" && memoryNpcId(event) === "1EC03C";
}

export const bowelsTriggers: EncounterTriggers<State> = [
  {
    id: "hero-debuff",
    eventKind: "GainsEffect",
    match: { effectId: ["1060", "1062"] },
    condition: isLocalInP3,
    postRun: ({ state, event }) => {
      const hero = event.effectId === "1060" ? "chaos" : "exdeath";
      return {
        state: { ...state, bowels: { ...state.bowels, hero } },
        alerts: [callout(`boaAttack.${hero}`, { severity: "info" })],
      };
    },
  },
  {
    id: "bowels-of-agony",
    eventKind: "StartsUsing",
    match: { source: chaos, abilityId: "BAF2" },
    response: responses.aoe(),
  },
  {
    id: "boa-element-collect",
    eventKind: "GainsEffect",
    match: { effectId: ["640", "641"] },
    condition: inP3,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined || event.durationMs <= 0) {
        return state;
      }
      const element = event.effectId === "640" ? "fire" : "water";
      const { players, durations } = state.bowels;
      return {
        ...state,
        bowels: {
          ...state.bowels,
          players: { ...players, [id]: { element, name: event.target } },
          durations: { ...durations, [element]: durations[element] ?? event.durationMs },
        },
      };
    },
  },
  {
    id: "boa-wind-collect",
    eventKind: "GainsEffect",
    match: { effectId: ["642", "643"] },
    condition: isLocalInP3,
    updateState: ({ state, event }) => ({
      ...state,
      bowels: { ...state.bowels, wind: event.effectId === "642" ? "head" : "tail" },
    }),
  },
  {
    id: "boa-debuff-preview",
    eventKind: "GainsEffect",
    match: { effectId: ["642", "643"] },
    condition: isLocalInP3,
    delayMs: 100,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event, world }) => {
      const wind = event.effectId === "642" ? "head" : "tail";
      const short = shortElement(state.bowels);
      const element = state.bowels.players[world.player.id ?? ""]?.element;
      const options = { severity: "info", durationMs: 14900 } as const;
      if (short === undefined) {
        return { alerts: [callout("boaPersonalWind", { ...options, values: { wind } })] };
      }
      const alert =
        element === undefined
          ? callout("boaShortWind", { ...options, values: { short, wind } })
          : callout("boaShortElementWind", { ...options, values: { short, element, wind } });
      return { alerts: [alert] };
    },
  },
  {
    id: "boa-crystal-positions",
    eventKind: "CombatantMemory",
    condition: ({ state, event }) => inP3({ state }) && event.change === "Add",
    updateState: ({ state, event }) => {
      const crystal = crystalTypes[memoryNpcId(event) ?? ""];
      const point = crystal === undefined ? undefined : memoryPosition(event);
      const bearing = point === undefined ? undefined : bearingRadians(center, point);
      if (crystal === undefined || bearing === undefined) {
        return state;
      }
      const direction = direction8(bearing);
      if (isCardinal(direction)) {
        return state;
      }
      return {
        ...state,
        bowels: {
          ...state.bowels,
          directions: { ...state.bowels.directions, [crystal]: direction },
        },
      };
    },
  },
  {
    id: "boa-crystal-preview",
    eventKind: "CombatantMemory",
    condition: isWindCrystal,
    delayMs: 3000,
    suppressMs: 1000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, context, world }) => ({
      alerts: [crystalPreview(state.bowels, world, readDancingMadOptions(context.options).boa)],
    }),
  },
  {
    id: "boa-element-resolution",
    eventKind: "GainsEffect",
    match: { effectId: ["640", "641"] },
    condition: ({ state, event }) => inP3({ state }) && event.durationMs > 0,
    instance: ({ effectId }) => effectId,
    suppressMs: 1000,
    delayMs: beforeEffectExpires(4000),
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event, context, world }) => ({
      alerts: [
        crystalResolution(
          state.bowels,
          world,
          readDancingMadOptions(context.options).boa,
          event.effectId === "640" ? "fire" : "water",
        ),
      ],
    }),
  },
  {
    id: "boa-next-long-crystal",
    eventKind: "ActionEffect",
    match: { source: chaos, abilityId: ["BAF3", "BAF6"] },
    condition: ({ state, event }) =>
      inP3({ state }) &&
      !state.bowels.afterShockwave &&
      shortElement(state.bowels) === (event.abilityId === "BAF3" ? "fire" : "water"),
    suppressMs: 100000,
    postRun: ({ state, event }) => {
      const long = otherElement(event.abilityId === "BAF3" ? "fire" : "water");
      return {
        alerts: [
          callout("boaLongWindLater", {
            severity: "info",
            durationMs: 27000,
            values: {
              long,
              longDir: state.bowels.directions[long] ?? "Unknown",
              windDir: state.bowels.directions.wind ?? "Unknown",
            },
          }),
        ],
      };
    },
  },
  {
    id: "boa-shockwave-complete",
    eventKind: "ActionEffect",
    match: { source: chaos, abilityId: "BAFF" },
    condition: inP3,
    updateState: ({ state }) => ({ ...state, bowels: { ...state.bowels, afterShockwave: true } }),
  },
  {
    id: "boa-next-wind",
    eventKind: "ActionEffect",
    match: { source: chaos, abilityId: ["BAF3", "BAF6"] },
    condition: ({ state }) => inP3({ state }) && state.bowels.afterShockwave,
    suppressMs: 100000,
    postRun: ({ state, world, context }) => {
      const strategy = readDancingMadOptions(context.options).boa;
      const dir = windDestination(state.bowels.directions.wind, world, strategy);
      return {
        alerts: [
          callout(strategy === "lb3" ? "boaKnockbackLater" : "boaWindLater", {
            severity: "info",
            values: { dir: dir ?? "Unknown" },
          }),
        ],
      };
    },
  },
  {
    id: "boa-wind-resolved",
    eventKind: "LosesEffect",
    match: { effectId: ["642", "643"] },
    condition: isLocalInP3,
    updateState: ({ state, event }) => {
      const removed = event.effectId === "642" ? "head" : "tail";
      return state.bowels.wind === removed
        ? { ...state, bowels: { ...state.bowels, wind: null } }
        : state;
    },
  },
  {
    id: "p3-thunder-raidwide",
    eventKind: "StartsUsing",
    match: { source: exdeath, abilityId: "BB12" },
    postRun: ({ event }) => ({
      alerts: [
        callout("thunderAwayFromExdeath", { severity: "info", durationMs: event.castTimeMs }),
      ],
    }),
  },
  {
    id: "p3-thunder-cleave",
    eventKind: "StartsUsing",
    match: { source: exdeath, abilityId: "BB09" },
    postRun: ({ world }) => {
      const role = world.player.role();
      return {
        alerts: [
          callout(role === "tank" ? "thunderCleaveSwap" : "thunderAvoidCleaves", {
            severity: role === "tank" || role === "healer" ? "alert" : "info",
          }),
        ],
      };
    },
  },
  {
    id: "p3-thunder-swap",
    eventKind: "ActionEffect",
    match: { source: exdeath, abilityId: "BB09" },
    condition: ({ world, event }) =>
      world.player.isRole("tank") && world.actor(event.targetId).id !== undefined,
    suppressMs: 4000,
    postRun: (context) => ({
      alerts: [callout(isYou(context) ? "thunderSwapAway" : "thunderSwapNear")],
    }),
  },
  {
    id: "p3-implosion",
    eventKind: "StartsUsing",
    match: { source: chaos, abilityId: ["BAFD", "BAFE"] },
    postRun: ({ event }) => ({
      alerts: [
        callout(event.abilityId === "BAFD" ? "implosionSidesFirst" : "implosionFrontBackFirst", {
          severity: "info",
        }),
      ],
    }),
  },
  {
    id: "vacuum-wave",
    eventKind: "StartsUsing",
    match: { source: exdeath, abilityId: "BB13" },
    postRun: ({ state, event, world, context }) => {
      const current = readDancingMadOptions(context.options).boa;
      const dir = windDestination(state.bowels.directions.wind, world, current);
      const vacuumFacing = state.bowels.wind ?? "none";
      const durationMs = event.castTimeMs + 800;
      if (dir === undefined) {
        return {
          alerts: [callout("boaVacuumWithoutDirection", { durationMs, values: { vacuumFacing } })],
        };
      }
      return {
        alerts: [
          callout("boaVacuumWave", {
            durationMs,
            values: { vacuumFacing, dir },
          }),
        ],
      };
    },
  },
  {
    id: "vacuum-wave-tank-limit-break",
    eventKind: "StartsUsing",
    match: { source: exdeath, abilityId: "BB13" },
    condition: ({ world, context }) =>
      world.player.isRole("tank") && readDancingMadOptions(context.options).boa === "lb3",
    delayMs: beforeCastEnds(2000),
    task: { cancelOn: endKefkaPhase },
    alert: callout("tankLimitBreak", { severity: "alarm" }),
  },
];

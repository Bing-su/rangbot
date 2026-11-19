import {
  type EncounterDefinition,
  beforeCastEnds,
  beforeEffectExpires,
  callout,
  canCleanse,
  defineEncounter,
  isYou,
} from "$src/content/api";

import { comboTriggers } from "./combos";
import { positionTriggers } from "./positions";
import { type State, eater, grief, info, quantumLevel } from "./state";

const bosses = [grief, eater] as const;
const towerOpening = "opening/main/abyssal-dawn-abyssal-sun-453";
const towerPrediction = "drain-one/main/abyssal-sun-prediction";
const towerThird = "spinelash-three/main/abyssal-dawn-abyssal-sun-12571";
const towerEvents = [towerOpening, towerPrediction, towerThird] as const;

export const encounter = defineEncounter({
  id: "dt-deep-dungeon-the-final-verse-quantum",
  zoneId: "51F",
  initialState: (): State => ({
    offerings: {},
    blaze: null,
    boundsCasts: 0,
    walls: [],
    blade: null,
    followup: null,
    hellishEarth: false,
    eruptions: 0,
    lashings: null,
    sinBearer: false,
  }),
  resetOn: [{ eventKind: "ActorControl", match: { command: "4000000F" } }],
  triggers: [
    {
      id: "tower-light-vengeance",
      on: { kind: "timelineCue", eventId: [towerOpening, towerPrediction], beforeMs: 16000 },
      condition: ({ state }) => quantumLevel(state) >= 35,
      alert: callout("towerLight", info),
    },
    {
      id: "towers",
      on: { kind: "timelineCue", eventId: towerEvents, beforeMs: 4000 },
      condition: ({ state }) => quantumLevel(state) < 35,
      alert: callout("towersThenAoe"),
    },
    {
      id: "towers-bleed",
      on: { kind: "timelineCue", eventId: towerEvents, beforeMs: 4000 },
      condition: ({ state }) => quantumLevel(state) >= 35,
      alert: callout("towersThenBleed"),
    },
    {
      id: "offerings",
      eventKind: "GainsEffect",
      match: { effectId: ["24A", "3FA", "11DA", "11DB", "11DC"], target: bosses },
      updateState: ({ event, state }) => ({
        ...state,
        offerings: { ...state.offerings, [event.effectId]: Number.parseInt(event.count, 16) },
      }),
    },
    {
      id: "boss-hp-difference",
      eventKind: "GainsEffect",
      match: { effectId: ["9F6", "105F"], target: bosses },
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
    ...positionTriggers,
    {
      id: "partner-stack",
      eventKind: "headMarker",
      match: { markerId: ["004D", "004E"] },
      condition: isYou,
      postRun: ({ event }) => ({
        alerts: [callout(event.markerId === "004D" ? "darkPartner" : "lightPartner", info)],
      }),
    },
    ...comboTriggers,
    {
      id: "stack-for-chains",
      eventKind: "headMarker",
      match: { markerId: "0061" },
      condition: isYou,
      alert: callout("stackForChains", info),
    },
    {
      id: "break-chains",
      eventKind: "GainsEffect",
      match: { effectId: ["301", "11D3"] },
      condition: isYou,
      postRun: ({ state }) => ({
        alerts: [callout(quantumLevel(state) < 20 ? "breakChains" : "breakSearingChains")],
      }),
    },
    {
      id: "spinelash",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      postRun: (context) => {
        if (isYou(context)) {
          return { alerts: [callout("spinelashSelf")] };
        }
        const { target } = context.event;
        return {
          alerts: [
            target
              ? callout("spinelashOther", { values: { player: target } })
              : callout("spinelash"),
          ],
        };
      },
    },
    {
      id: "vodoriga",
      eventKind: "AddedCombatant",
      match: { npcNameId: "14039" },
      alert: callout("killAdd", info),
    },
    {
      id: "shackles",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC72", "AF01"], source: eater },
      alert: callout("shackles", info),
    },
    {
      id: "hellish-earth-tether",
      eventKind: "Tether",
      match: { id: "0005", source: grief },
      postRun: (context) => ({
        alerts: [
          isYou(context)
            ? callout("tetherSelf", info)
            : callout("tetherOther", { ...info, values: { player: context.event.target } }),
        ],
      }),
    },
    {
      id: "hellish-earth-draw-in",
      eventKind: "StartsUsing",
      match: { abilityId: "AC78", source: grief },
      alert: callout("aoeDrawIn"),
    },
    {
      id: "hellish-earth-gain",
      eventKind: "GainsEffect",
      match: { effectId: "11D6" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, hellishEarth: true }),
    },
    {
      id: "arcane-font",
      eventKind: "AddedCombatant",
      match: { npcNameId: "14042" },
      suppressMs: 1000,
      alert: callout("killTowers", info),
    },
    {
      id: "eruption",
      eventKind: "StartsUsing",
      match: { abilityId: "AC7C", source: grief },
      suppressMs: 7000,
      postRun: ({ state }) => ({
        state: { ...state, eruptions: state.eruptions + 1 },
        alerts: state.hellishEarth && state.eruptions < 2 ? [] : [callout("baitThree", info)],
      }),
    },
    {
      id: "lashings-position",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC7D", "AC7E"], source: grief },
      updateState: ({ event, state }) => ({
        ...state,
        lashings: event.abilityId === "AC7D" ? "left" : "right",
      }),
    },
    {
      id: "lashings-tankbuster",
      eventKind: "StartsUsing",
      match: { abilityId: "AC7F", source: grief },
      alert: callout("tankbusterBleed"),
    },
    {
      id: "lashings-laser",
      eventKind: "StartsUsing",
      match: { abilityId: "AC81", source: grief },
      postRun: ({ state }) => ({
        state: { ...state, lashings: null },
        alerts: [callout("avoidLaser", { ...info, values: { side: state.lashings ?? "unknown" } })],
      }),
    },
    {
      id: "unholy-darkness",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC84", "AC90"], source: eater },
      alert: callout("bleedAoe"),
    },
    {
      id: "crime-and-punishment",
      eventKind: "StartsUsing",
      match: { abilityId: "AC85", source: eater },
      alert: callout("getDark", info),
    },
    {
      id: "first-sin-bearer",
      eventKind: "ActionEffect",
      match: { abilityId: "AC86", source: eater },
      postRun: (context) => ({
        alerts: [
          isYou(context)
            ? callout("sinBearerSelf", info)
            : callout("sinBearerOther", { ...info, values: { player: context.event.target } }),
        ],
      }),
    },
    {
      id: "sin-bearer-gain",
      eventKind: "GainsEffect",
      match: { effectId: "11D7" },
      condition: isYou,
      postRun: ({ event, state }) => ({
        state: { ...state, sinBearer: true },
        alerts: Number.parseInt(event.count, 16) === 14 ? [callout("passSinBearer")] : [],
      }),
    },
    {
      id: "sin-bearer-lose",
      eventKind: "LosesEffect",
      match: { effectId: "11D7" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, sinBearer: false }),
    },
    {
      id: "doom",
      eventKind: "GainsEffect",
      match: { effectId: "11F2" },
      condition: canCleanse,
      postRun: ({ event }) => ({
        alerts: [callout("cleanseDoom", { values: { player: event.target } })],
      }),
    },
    {
      id: "light-drain-aether",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC61", "AC62"], source: grief },
      delayMs: (context) =>
        context.event.abilityId === "AC61" ? 0 : beforeCastEnds(5000)(context),
      postRun: ({ state }) => ({
        alerts: [callout(state.sinBearer ? "stayDark" : "getLight", info)],
      }),
    },
    {
      id: "dark-drain-aether",
      eventKind: "StartsUsing",
      match: { abilityId: ["AC63", "AC65"], source: eater },
      delayMs: (context) =>
        context.event.abilityId === "AC63" ? 0 : beforeCastEnds(4000)(context),
      alert: callout("getDark", info),
    },
    {
      id: "flameborn",
      eventKind: "AddedCombatant",
      match: { npcNameId: "14041" },
      suppressMs: 1000,
      alert: callout("baitFlameborn", info),
    },
    {
      id: "flameborn-self-destruct",
      eventKind: "StartsUsing",
      match: { abilityId: "AC8B", source: "Flameborn" },
      alert: callout("global.aoe"),
    },
    {
      id: "borrowed-time",
      eventKind: "GainsEffect",
      match: { effectId: "11D1", target: bosses },
      postRun: ({ event }) => ({
        alerts: [callout("bossDead", { ...info, values: { target: event.target } })],
      }),
    },
  ],
} satisfies EncounterDefinition<State>);

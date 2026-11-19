import { type EncounterDefinition, callout, defineEncounter, responses } from "$src/content/api";

import { type ColdFeatState, coldFeatTriggers } from "./cold-feat";

export type State = ColdFeatState & {
  storm: boolean | null;
  seenFire: boolean;
  seenWater: boolean;
  pastFirstTiles: boolean;
};
const kahderyor = "Kahderyor";
const gurfurlur = "Gurfurlur";
const tileFlags = "00020001";
const info = { severity: "info" } as const;

export const encounter = defineEncounter({
  id: "dt-dungeon-worqor-zormor",
  zoneId: "4A9",
  initialState: (): State => ({
    fluffleCount: null,
    cleaves: {},
    tethers: [],
    followup: [],
    storm: null,
    seenFire: false,
    seenWater: false,
    pastFirstTiles: false,
  }),
  triggers: [
    {
      id: "observe-arena-opening",
      eventKind: "SystemLogMessage",
      match: { id: ["7DC", "7DD"], param1: ["1188", "118D"] },
      updateState: ({ event, state }) =>
        event.param1 === "1188"
          ? { ...state, fluffleCount: state.fluffleCount ?? 0 }
          : { ...state, storm: state.storm ?? false },
    },
    ...coldFeatTriggers,
    {
      id: "wind-unbound",
      eventKind: "StartsUsing",
      match: { abilityId: "8DBA", source: kahderyor },
      response: responses.aoe(),
    },
    {
      id: "crystalline-storm",
      eventKind: "StartsUsing",
      match: { abilityId: "8DBE", source: kahderyor },
      updateState: ({ state }) => ({ ...state, storm: true }),
    },
    {
      id: "wind-shot",
      eventKind: "StartsUsing",
      match: { abilityId: "8DBC", source: kahderyor },
      postRun: ({ state }) => {
        let message = "stackDonuts";
        if (state.storm !== null) {
          message = state.storm ? "stackDonutsInLines" : "stackDonutsInHole";
        }
        return { alerts: [callout(message, info)] };
      },
    },
    {
      id: "earthen-shot",
      eventKind: "StartsUsing",
      match: { abilityId: "8DBB", source: kahderyor },
      postRun: ({ state }) => {
        let message = "global.spread";
        if (state.storm !== null) {
          message = state.storm ? "spreadAwayFromLines" : "spreadAwayFromPuddle";
        }
        return { alerts: [callout(message, info)] };
      },
    },
    {
      id: "eye-of-the-fierce",
      eventKind: "StartsUsing",
      match: { abilityId: ["8DC5", "8DC6"], source: kahderyor },
      postRun: ({ event }) => ({
        alerts: [callout(event.abilityId === "8DC5" ? "outAndLookAway" : "inAndLookAway")],
      }),
    },
    {
      id: "seed-crystals",
      eventKind: "StartsUsing",
      match: { abilityId: "8DC3", source: kahderyor },
      alert: callout("spreadThenBreakCrystals", { ...info, durationMs: 7000 }),
    },
    {
      id: "heaving-haymaker",
      eventKind: "StartsUsing",
      match: { abilityId: "8DAD", source: gurfurlur },
      response: responses.aoe(),
    },
    {
      id: "enduring-glory",
      eventKind: "StartsUsing",
      match: { abilityId: "8DE0", source: gurfurlur },
      response: responses.bigAoe(),
    },
    {
      id: "sledgehammer",
      eventKind: "StartsUsing",
      match: { abilityId: "8DD9", source: gurfurlur },
      alert: callout("stackThree", { ...info, durationMs: 6000 }),
    },
    {
      id: "arcane-stomp",
      eventKind: "ActionEffect",
      match: { abilityId: "8DDF", source: gurfurlur },
      updateState: ({ state }) => ({ ...state, pastFirstTiles: true }),
      alert: callout("absorbOrbs", { ...info, durationMs: 20000 }),
    },
    {
      id: "first-tiles-ended",
      eventKind: "ActionEffect",
      match: { abilityId: "8DDB", source: gurfurlur },
      updateState: ({ state }) => ({ ...state, pastFirstTiles: true }),
    },
    {
      id: "first-water",
      eventKind: "MapEffect",
      match: { flags: tileFlags, location: "1B" },
      condition: ({ state }) => !state.seenWater && !state.pastFirstTiles,
      updateState: ({ state }) => ({ ...state, seenWater: true }),
      delayMs: 2000,
      alert: callout("knockbackFromWest", { durationMs: 7000 }),
    },
    {
      id: "first-fire",
      eventKind: "MapEffect",
      match: { flags: tileFlags, location: "1A" },
      condition: ({ state }) => !state.seenFire && !state.pastFirstTiles,
      updateState: ({ state }) => ({ ...state, seenFire: true }),
      delayMs: 2000,
      alert: callout("towardFireThenSpread", { durationMs: 9000 }),
    },
    {
      id: "fire-water-combo",
      eventKind: "MapEffect",
      match: { flags: tileFlags, location: ["19", "1A"] },
      condition: ({ event, state }) => event.location === "19" || state.pastFirstTiles,
      postRun: ({ event, state }) => ({
        state: { ...state, pastFirstTiles: true },
        alerts: [
          callout(event.location === "19" ? "fireKnockbackFromEast" : "fireKnockbackFromWest", {
            durationMs: 9000,
          }),
        ],
      }),
    },
    {
      id: "first-wind-knockback",
      eventKind: "MapEffect",
      match: { flags: tileFlags, location: "1D" },
      delayMs: 4000,
      alert: callout("knockbackAndAoe", info),
    },
    {
      id: "second-wind-knockback",
      eventKind: "MapEffect",
      match: { flags: tileFlags, location: "1D" },
      delayMs: 20400,
      alert: callout("knockbackAndTornadoes", info),
    },
  ],
} satisfies EncounterDefinition<State>);

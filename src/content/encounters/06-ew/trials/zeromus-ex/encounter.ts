import {
  type EncounterDefinition,
  actionExecutionKey,
  beforeEffectExpires,
  callout,
  defineEncounter,
  isYou,
  responses,
} from "$src/content/api";

import { type State, boss, miasmicBlasts } from "./blasts";

const flow = new Map<string, "north" | "middle" | "south">([
  ["02", "north"],
  ["03", "middle"],
  ["04", "south"],
]);

export const encounter = defineEncounter({
  id: "ew-trial-zeromus-ex",
  zoneId: "491",
  initialState: (): State => ({
    phase: "one",
    sableExecutions: [],
    blasts: {},
    blastWave: 0,
    busters: [],
    stack: null,
    forkedOnYou: false,
    blackHoleOnYou: false,
    flareMechanic: null,
    noxTargets: [],
    flow: null,
  }),
  triggers: [
    {
      id: "flare-cue",
      on: {
        kind: "timelineCue",
        eventId: "fight/opening/flare-1018",
        beforeMs: 13000,
        suppressMs: 20000,
      },
      alert: callout("global.getTowers", { severity: "info" }),
    },
    {
      id: "big-bang-cue",
      on: {
        kind: "timelineCue",
        eventId: "fight/opening/big-bang-1581",
        beforeMs: 13000,
        suppressMs: 20000,
      },
      alert: callout("global.spread"),
    },
    {
      id: "big-crunch-cue",
      on: {
        kind: "timelineCue",
        eventId: "fight/opening/big-crunch-2880",
        beforeMs: 13000,
        suppressMs: 20000,
      },
      alert: callout("global.spread"),
    },
    {
      id: "abyssal-nox",
      eventKind: "GainsEffect",
      match: { effectId: "6E9" },
      suppressMs: 5000,
      alert: callout("healToFull"),
    },
    {
      id: "sable-thread",
      eventKind: "ActionEffect",
      match: { abilityId: "8AEF", source: boss },
      condition: ({ state, event }) => !state.sableExecutions.includes(actionExecutionKey(event)),
      postRun: ({ state, event, world }) => {
        const count = state.sableExecutions.length === 0 ? 6 : 7;
        let warning = callout("lineStack", { values: { count } });
        if (world.player.matches(event.targetId)) {
          warning = callout("lineStackOnYou", { values: { count } });
        } else if (event.target !== "") {
          warning = callout("lineStackOn", { values: { count, player: event.target } });
        }
        return {
          state: {
            ...state,
            sableExecutions: [...state.sableExecutions, actionExecutionKey(event)],
          },
          alerts: [warning],
        };
      },
    },
    {
      id: "dark-matter-target",
      eventKind: "headMarker",
      match: { markerId: "016C" },
      postRun: ({ state, event, world }) => {
        const id = world.actor(event.targetId).id;
        if (id === undefined || state.busters.includes(id)) {
          return {};
        }
        return {
          state: { ...state, busters: [...state.busters, id] },
          alerts: world.player.matches(id) ? [callout("global.tankBusterOnYou")] : [],
        };
      },
    },
    {
      id: "dark-matter-others",
      eventKind: "headMarker",
      match: { markerId: "016C" },
      delayMs: 500,
      suppressMs: 2000,
      postRun: ({ state, world }) => ({
        alerts: state.busters.some((id) => world.player.matches(id))
          ? []
          : [callout("tankBusters", { severity: "info" })],
      }),
    },
    {
      id: "dark-matter-cleanup",
      eventKind: "ActionEffect",
      match: { abilityId: "8B84", source: boss },
      suppressMs: 5000,
      updateState: ({ state }) => ({ ...state, busters: [], forkedOnYou: false, stack: null }),
    },
    {
      id: "visceral-whirl",
      eventKind: "StartsUsing",
      match: { abilityId: ["8B43", "8B46"], source: boss },
      postRun: ({ state, event }) => ({
        state: { ...state, blasts: {}, blastWave: state.blastWave + 1 },
        alerts: [callout(event.abilityId === "8B43" ? "whirlNe" : "whirlNw", { severity: "info" })],
      }),
    },
    miasmicBlasts,
    {
      id: "crunch-or-bang",
      eventKind: "StartsUsing",
      match: { abilityId: ["8B4C", "8B4D"], source: boss },
      alert: callout("global.bleedAoe", { severity: "info" }),
    },
    {
      id: "forked-lightning",
      eventKind: "GainsEffect",
      match: { effectId: "ED7" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, forkedOnYou: true }),
      delayMs: beforeEffectExpires(6000),
      alert: callout("forkedLightning", { severity: "alarm", durationMs: 5000 }),
    },
    {
      id: "dark-beckons-target",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      condition: ({ state }) => state.phase === "one",
      updateState: ({ state, event, world }) => {
        const id = world.actor(event.targetId).id;
        return id === undefined ? state : { ...state, stack: { id, name: event.target } };
      },
    },
    {
      id: "dark-beckons-stack",
      eventKind: "headMarker",
      match: { markerId: ["003E", "016C"] },
      condition: ({ state }) => state.phase === "one" && state.stack !== null,
      delayMs: ({ state }) => (state.busters.length >= 2 ? 0 : 1000),
      suppressMs: 10000,
      postRun: ({ state, world }) => {
        const target = state.stack;
        const next = { ...state, stack: null, forkedOnYou: false };
        if (
          target === null ||
          state.forkedOnYou ||
          state.busters.some((id) => world.player.matches(id))
        ) {
          return { state: next };
        }
        const warning = world.player.matches(target.id)
          ? callout("global.stackOnYou")
          : callout("global.stackOnPlayer", { values: { player: target.name } });
        return { state: next, alerts: [warning] };
      },
    },
    {
      id: "acceleration-bomb",
      eventKind: "GainsEffect",
      match: { effectId: "A61" },
      condition: isYou,
      delayMs: beforeEffectExpires(3000),
      response: responses.stopEverything(),
    },
    {
      id: "bait-tethers",
      eventKind: "headMarker",
      match: { markerId: "0146" },
      suppressMs: 5000,
      alert: callout("groupMiddle"),
    },
    {
      id: "break-tether",
      eventKind: "Tether",
      match: { id: ["00A3", "010B"] },
      condition: ({ event, world }) =>
        world.player.matches(event.sourceId) || world.player.matches(event.targetId),
      suppressMs: 10000,
      postRun: ({ event, world }) => ({
        alerts: [
          callout("breakTether", {
            values: { partner: world.player.matches(event.sourceId) ? event.target : event.source },
          }),
        ],
      }),
    },
    {
      id: "black-hole",
      eventKind: "headMarker",
      match: { markerId: "014A" },
      condition: isYou,
      updateState: ({ state }) => ({ ...state, blackHoleOnYou: true }),
    },
    {
      id: "fractured-eventide",
      eventKind: "StartsUsing",
      match: { abilityId: ["8B3C", "8B3D"], source: boss },
      postRun: ({ state, event }) => {
        const east = event.abilityId === "8B3C";
        const direction = east ? "NE" : "NW";
        const alerts = [
          callout(`global.direction.${direction}`, {
            speechKey: state.blackHoleOnYou ? undefined : `global.direction.${direction}`,
          }),
        ];
        if (state.blackHoleOnYou) {
          alerts.unshift(callout(east ? "eastBlackHole" : "westBlackHole", { severity: "alarm" }));
        }
        return { state: { ...state, blackHoleOnYou: false }, alerts };
      },
    },
    {
      id: "flare-towers",
      eventKind: "StartsUsing",
      match: { abilityId: ["8B5E", "8B5F"], source: boss },
      postRun: ({ state, event }) => {
        const spread = event.abilityId === "8B5E";
        return {
          state: { ...state, flareMechanic: spread ? "spread" : "stack", noxTargets: [] },
          alerts: [callout(spread ? "towersSpread" : "towersPartners", { durationMs: 6000 })],
        };
      },
    },
    {
      id: "nox-target",
      eventKind: "headMarker",
      match: { markerId: "00C5" },
      postRun: ({ state, event, world }) => {
        const id = world.actor(event.targetId).id;
        if (id === undefined || state.noxTargets.includes(id)) {
          return {};
        }
        const rule = state.flareMechanic;
        return {
          state: { ...state, noxTargets: [...state.noxTargets, id] },
          alerts:
            rule !== null && world.player.matches(id)
              ? [callout(rule === "stack" ? "partnersNox" : "spreadNox", { severity: "alarm" })]
              : [],
        };
      },
    },
    {
      id: "nox-others",
      eventKind: "headMarker",
      match: { markerId: "00C5" },
      delayMs: ({ state }) => (state.noxTargets.length >= 2 ? 0 : 500),
      suppressMs: 5000,
      postRun: ({ state, world }) => ({
        alerts:
          state.flareMechanic === null || state.noxTargets.some((id) => world.player.matches(id))
            ? []
            : [callout(state.flareMechanic === "stack" ? "partnerStack" : "global.spread")],
      }),
    },
    {
      id: "rend-the-rift",
      eventKind: "StartsUsing",
      match: { abilityId: "8C0D", source: boss },
      updateState: ({ state }) => ({ ...state, phase: "two", stack: null }),
      response: responses.aoe(),
    },
    {
      id: "rend-the-rift-fallback",
      eventKind: "ActionEffect",
      match: { abilityId: "8C0D", source: boss },
      updateState: ({ state }) => ({ ...state, phase: "two", stack: null }),
    },
    {
      id: "nostalgia",
      eventKind: "ActionEffect",
      match: { abilityId: "8B6B", source: boss },
      suppressMs: 5000,
      response: responses.bigAoe(),
    },
    {
      id: "flow-of-the-abyss",
      eventKind: "MapEffect",
      match: { flags: "00020001", location: ["02", "03", "04"] },
      postRun: ({ state, event }) => {
        // The matcher admits exactly the three arena lanes included in the source map.
        const direction = flow.get(event.location);
        return direction === undefined
          ? {}
          : {
              state: { ...state, flow: direction },
              alerts: [callout(direction, { severity: "info" })],
            };
      },
    },
    {
      id: "akh-rhai",
      eventKind: "headMarker",
      match: { markerId: "0017" },
      condition: isYou,
      postRun: ({ state }) => ({
        state: { ...state, flow: null },
        alerts: [callout(state.flow === null ? "global.spread" : `${state.flow}Spread`)],
      }),
    },
    {
      id: "akh-rhai-followup",
      eventKind: "ActionEffect",
      match: { abilityId: "8B74", source: boss },
      suppressMs: 5000,
      response: responses.moveAway(),
    },
    {
      id: "umbral-prism",
      eventKind: "headMarker",
      match: { markerId: "00D3" },
      suppressMs: 2000,
      postRun: ({ state }) => ({
        state: { ...state, flow: null },
        alerts: [callout(state.flow === null ? "enumeration" : `${state.flow}Enumeration`)],
      }),
    },
    {
      id: "umbral-rays",
      eventKind: "headMarker",
      match: { markerId: "003E" },
      condition: ({ state }) => state.phase === "two",
      postRun: ({ state }) => ({
        state: { ...state, flow: null },
        alerts: [callout(state.flow === null ? "global.stackMarker" : `${state.flow}Stack`)],
      }),
    },
  ],
} satisfies EncounterDefinition<State>);

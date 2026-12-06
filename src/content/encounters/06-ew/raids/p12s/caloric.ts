import { callout, responses } from "$src/content/api";
import { sortBy } from "es-toolkit";

import type { Trigger } from "./settings";
import { type Heat, markerId, pallas } from "./state";

export const caloricTriggers = [
  {
    id: "caloric-first-marker",
    eventKind: "headMarker",
    condition: ({ state, event }) =>
      state.caloric.round <= 1 && markerId(state, event.markerId) === 0x012f,
    updateState: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined || state.caloric.beacons[id] !== undefined) {
        return state;
      }
      return {
        ...state,
        caloric: { ...state.caloric, beacons: { ...state.caloric.beacons, [id]: event.target } },
      };
    },
  },
  {
    id: "caloric-first-beacons",
    eventKind: "StartsUsing",
    match: { abilityId: "8338", source: pallas },
    condition: ({ state }) => state.caloric.round === 1,
    delayMs: 1000,
    task: { policy: "keepPending", cancelOn: { triggerId: "pallas-phase" } },
    postRun: ({ state, world }) => {
      const entries = Object.entries(state.caloric.beacons);
      const [first, second] = entries;
      if (entries.length !== 2 || first === undefined || second === undefined) {
        return {};
      }
      if (world.player.matches(first[0]) || world.player.matches(second[0])) {
        const partner = world.player.matches(first[0]) ? second[1] : first[1];
        return { alerts: [callout("fireBeacon", { values: { partner } })] };
      }
      return {
        alerts: [
          callout("fireBeacons", {
            severity: "info",
            values: { first: first[1], second: second[1] },
          }),
        ],
      };
    },
  },
  {
    id: "caloric-first-buffs",
    eventKind: "GainsEffect",
    match: { effectId: ["E06", "E07"] },
    condition: ({ state }) => state.caloric.round === 1,
    postRun: ({ state, event, world }) => {
      const id = world.actor(event.targetId).id;
      if (id === undefined) {
        return {};
      }
      const heat: Heat = event.effectId === "E06" ? "fire" : "wind";
      const group = { ...state.caloric.group, [id]: { name: event.target, heat } };
      const again = heat === "fire" && event.durationMs < 12000 && world.player.matches(id);
      return {
        state: { ...state, caloric: { ...state.caloric, group } },
        alerts: again ? [callout("fireAgain")] : [],
      };
    },
  },
  {
    id: "caloric-first-assignment",
    eventKind: "ActionEffect",
    match: { abilityId: "8338", source: pallas },
    condition: ({ state }) => state.caloric.round === 1,
    delayMs: 2000,
    suppressMs: 1000,
    task: { policy: "keepPending", cancelOn: { triggerId: "pallas-phase" } },
    postRun: ({ state, world }) => {
      const self = world.player.id;
      const first = self === undefined ? null : (state.caloric.group[self]?.heat ?? null);
      const next = { ...state, caloric: { ...state.caloric, first, group: {}, beacons: {} } };
      if (self === undefined || first === null) {
        return { state: next };
      }
      if (first === "wind" && state.caloric.beacons[self] !== undefined) {
        return {
          state: next,
          alerts: [callout("windBeacon", { severity: "info", durationMs: 8000 })],
        };
      }
      const members = Object.entries(state.caloric.group).filter(
        ([id, member]) =>
          id !== self &&
          member.heat === first &&
          (first === "fire" || state.caloric.beacons[id] === undefined),
      );
      const team = sortBy(members, [([, member]) => member.name])
        .map(([, member]) => member.name)
        .join(", ");
      return {
        state: next,
        alerts: [callout(`${first}Group`, { durationMs: 8000, values: { team } })],
      };
    },
  },
  {
    id: "caloric-first-final",
    eventKind: "GainsEffect",
    match: { effectId: "E06" },
    condition: ({ state, event }) => state.caloric.round === 1 && event.durationMs > 11000,
    delayMs: 12800,
    suppressMs: 2000,
    task: { policy: "keepPending", cancelOn: { triggerId: "pallas-phase" } },
    postRun: ({ state, world }) => {
      const id = world.player.id;
      if (state.caloric.first === "wind") {
        return { alerts: [callout("spreadWind")] };
      }
      return state.caloric.first === "fire" &&
        id !== undefined &&
        state.caloric.group[id] === undefined
        ? { alerts: [callout("stackFire")] }
        : {};
    },
  },
  {
    id: "caloric-second-markers",
    eventKind: "headMarker",
    postRun: ({ state, event, world }) => {
      const mark = markerId(state, event.markerId);
      const personal = world.player.matches(event.targetId);
      if (mark === 0x01d6) {
        return {
          alerts: [
            personal
              ? callout("fireMarkerSelf", { severity: "alarm" })
              : callout("fireMarkerOther", { severity: "info", values: { player: event.target } }),
          ],
        };
      }
      return mark === 0x01d5 && personal
        ? { alerts: [callout("windSpread", { severity: "info" })] }
        : {};
    },
  },
  {
    id: "caloric-fire-transfer",
    eventKind: "GainsEffect",
    match: { effectId: "E08" },
    condition: ({ state }) => state.caloric.round === 2,
    postRun: ({ state, event, world }) => {
      const carrier = world.actor(event.targetId).id;
      if (carrier === undefined || carrier === state.caloric.carrier) {
        return {};
      }
      const transfers = state.caloric.transfers + 1;
      const next = { ...state, caloric: { ...state.caloric, carrier, transfers } };
      const passed = state.caloric.carrier !== null && world.player.matches(state.caloric.carrier);
      if (passed || (world.player.matches(carrier) && transfers === 8)) {
        return {
          state: next,
          alerts: [callout("moveAway", { severity: "info", durationMs: 3000 })],
        };
      }
      return {
        state: next,
        alerts: world.player.matches(carrier) ? [callout("passFire", { durationMs: 3000 })] : [],
      };
    },
  },
  {
    id: "ekpyrosis",
    eventKind: "StartsUsing",
    match: { abilityId: "831E", source: pallas },
    delayMs: ({ state }) => (state.caloric.round === 2 ? 3000 : 0),
    alert: callout("ekpyrosis"),
  },
  {
    id: "ekpyrosis-spread",
    eventKind: "ActionEffect",
    match: { abilityId: "831F", source: pallas },
    delayMs: 500,
    suppressMs: 2000,
    response: responses.spread({ severity: "alert" }),
  },
] satisfies readonly Trigger[];

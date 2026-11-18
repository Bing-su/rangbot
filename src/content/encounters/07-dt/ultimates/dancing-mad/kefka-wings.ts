import {
  type EncounterTriggers,
  bearingRadians,
  callout,
  direction16,
  directions16,
  memoryNpcId,
  memoryPosition,
  responses,
} from "$src/content/api";

import { kefka } from "./phase";
import type { State } from "./state";

const center = { x: 100, y: 100 };
const inP2 = ({ state }: { state: State }) => state.phase === "p2";

function trineDirections({ first }: State["trines"]) {
  const observed = Object.values(first);
  const directions = directions16.filter((direction) => observed.includes(direction));
  const [firstDir, secondDir, thirdDir] = directions;
  return firstDir === undefined || secondDir === undefined || thirdDir === undefined
    ? undefined
    : { firstDir, secondDir, thirdDir };
}

export const wingTriggers: EncounterTriggers<State> = [
  {
    id: "ultimate-embrace",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "C24C" },
    response: responses.sharedTankBuster(),
  },
  {
    id: "forsaken-raidwide",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BABC" },
    response: responses.bigAoe({ durationMs: 6700 }),
  },
  {
    id: "future-or-past",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: ["BAD2", "BAD3"] },
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "BAD2" ? "future" : "past", { severity: "info" })],
    }),
  },
  {
    id: "p2-light-of-judgment",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BABD" },
    response: responses.bigAoe(),
  },
  {
    id: "trine-start",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: "BADF" },
    condition: ({ state }) => inP2({ state }) && state.trines.startedAtMs === null,
    updateState: ({ state, nowMs }) => ({
      ...state,
      trines: { ...state.trines, startedAtMs: nowMs },
    }),
  },
  {
    id: "trine-positions",
    eventKind: "CombatantMemory",
    condition: inP2,
    postRun: ({ event, nowMs, state }) => {
      const kind = memoryNpcId(event);
      const position = memoryPosition(event);
      if (
        event.change !== "Add" ||
        (kind !== "1EBFB2" && kind !== "1EBFB3") ||
        position === undefined
      ) {
        return undefined;
      }
      const trines = state.trines;
      if (Math.abs(position.x - center.x) < 1 && Math.abs(position.y - center.y) < 1) {
        return {
          state: { ...state, trines: { ...trines, facing: kind === "1EBFB2" ? "east" : "west" } },
        };
      }
      // Only the first group of three spawns in this window after the Trine action.
      if (
        trines.startedAtMs === null ||
        nowMs - trines.startedAtMs >= 2000 ||
        Object.keys(trines.first).length >= 3 ||
        trines.first[event.id] !== undefined
      ) {
        return undefined;
      }
      const bearing = bearingRadians(center, position);
      if (bearing === undefined) {
        return undefined;
      }
      const next = { ...trines, first: { ...trines.first, [event.id]: direction16(bearing) } };
      const values = trineDirections(next);
      return {
        state: { ...state, trines: next },
        alerts:
          values === undefined
            ? []
            : [callout("trinesLater", { severity: "info", durationMs: 12000, values })],
      };
    },
  },
  {
    id: "wings-of-destruction-side",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: ["BACD", "BACE"] },
    postRun: ({ event }) => ({
      alerts: [
        callout(event.abilityId === "BACD" ? "global.goRight" : "global.goLeft", {
          severity: "info",
        }),
      ],
    }),
  },
  {
    id: "wings-of-destruction-trines",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "C487" },
    postRun: ({ state, world }) => {
      const dirs = trineDirections(state.trines);
      const role = world.player.role();
      let wings = role === undefined ? "unknown" : "party";
      if (role === "tank") {
        wings = state.trines.facing ?? "tank";
      }
      const alert =
        dirs === undefined
          ? callout(`wings.${wings}`)
          : callout("wingsWithTrines", { values: { ...dirs, wings } });
      return { alerts: [alert] };
    },
  },
  {
    id: "aero-iii-assault",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "C3F7" },
    alert: callout("global.getUnder"),
  },
];

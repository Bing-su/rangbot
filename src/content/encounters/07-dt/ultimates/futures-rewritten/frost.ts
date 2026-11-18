import {
  type Direction8,
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  callout,
  canCleanse,
  direction8,
  directions8,
  isCardinal,
  isYou,
  responses,
  rotate8,
} from "$src/content/api";

import { readFuturesOptions } from "./settings";
import type { FrostState, State } from "./state";

const center = { x: 100, y: 100 };
const frost = "Usurper of Frost";
const knockbackOrder: readonly Direction8[] = ["N", "NW", "W", "SW", "S", "SE", "E", "NE"];
const banishIds = ["9D1C", "9D1D"] as const;
const stillnessIds = ["9D01", "9D02"] as const;
const routine: Partial<Record<string, FrostState["mechanic"]>> = {
  "9CFF": "diamond",
  "9CF3": "mirror",
  "9D14": "rampant",
};

function directionFromCenter(x: unknown, y: unknown): Direction8 | null {
  if (typeof x !== "number" || typeof y !== "number" || (x === 0 && y === 0)) {
    return null;
  }
  const bearing = bearingRadians(center, { x, y });
  return bearing === undefined ? null : direction8(bearing);
}

function rotation(player: Direction8, add: Direction8, strategy: "aacc" | "addposonly") {
  const delta = (directions8.indexOf(add) - directions8.indexOf(player) + 8) % 8;
  if (strategy === "aacc") {
    if (delta === 0 || delta === 4) {
      return "sinboundFastClockwise";
    }
    return delta < 4 ? "global.counterclockwise" : "global.clockwise";
  }
  if (delta === 0) {
    return "sinboundAddHere";
  }
  if (delta === 4) {
    return "sinboundAddOpposite";
  }
  return delta < 4 ? "sinboundAddClockwise" : "sinboundAddCounterclockwise";
}

function lightsteeped(world: RuleContext["world"]): number | undefined {
  const player = world.player.id;
  if (player === undefined) {
    return undefined;
  }
  const status = world.latestStatusApplication(player, ["8D1"]);
  if (status === undefined) {
    return undefined;
  }
  const current = world.statusEffect(status.event);
  return current.kind === "active"
    ? Number.parseInt(current.observation.event.count, 16)
    : undefined;
}

function observeRoutine({ event, state }: RuleContext<"StartsUsing" | "ActionEffect", State>) {
  const mechanic = routine[event.abilityId] ?? null;
  if (mechanic === state.frost.mechanic) {
    return state;
  }
  return { ...state, frost: { ...state.frost, mechanic } };
}

const frostRoutines = [
  {
    id: "frost-routine-cast",
    eventKind: "StartsUsing",
    match: { abilityId: ["9CFF", "9CF3", "9D14", "9D49", "9D36"] },
    updateState: observeRoutine,
  },
  {
    id: "frost-routine-impact",
    eventKind: "ActionEffect",
    match: { abilityId: ["9CFF", "9CF3", "9D14", "9D21", "9D22", "9D49", "9D36"] },
    updateState: observeRoutine,
  },
] satisfies EncounterTriggers<State>;

export const frostTriggers = [
  ...frostRoutines,
  {
    id: "quadruple-slap-first",
    eventKind: "StartsUsing",
    match: { source: frost, abilityId: "9CFF" },
    response: responses.tankBuster(),
    updateState: ({ event, state }) => ({
      ...state,
      frost: { ...state.frost, firstSlap: event.targetId },
    }),
  },
  {
    id: "quadruple-slap-second",
    eventKind: "StartsUsing",
    match: { source: frost, abilityId: "9D00" },
    postRun: (context) => {
      const { event, state, world } = context;
      const local = isYou(context);
      const severity = local || world.player.isRole("healer") ? "alert" : "info";
      if (local) {
        return { alerts: [callout("global.tankBusterOnYou", { severity })] };
      }
      const status = world.statusEffect({
        effectId: "1042",
        sourceId: event.sourceId,
        targetId: event.targetId,
      });
      const cleanse =
        state.frost.firstSlap === event.targetId && status.kind === "active" && canCleanse(context);
      return {
        alerts: [
          callout(cleanse ? "slapCleanse" : "global.tankBusterOnPlayer", {
            severity,
            values: { player: event.target },
          }),
        ],
      };
    },
  },
  {
    id: "diamond-dust",
    eventKind: "StartsUsing",
    match: { source: frost, abilityId: "9D05" },
    response: responses.bigAoe(),
    updateState: ({ state }) => ({ ...state, frost: { ...state.frost, mechanic: "diamond" } }),
  },
  {
    id: "diamond-dust-kick",
    eventKind: "StartsUsing",
    match: { source: "Oracle's Reflection", abilityId: ["9D0A", "9D0B"] },
    condition: ({ state }) => state.frost.mechanic === "diamond",
    updateState: ({ event, state }) => ({
      ...state,
      frost: { ...state.frost, kick: event.abilityId === "9D0A" ? "getOut" : "getIn" },
    }),
  },
  {
    id: "diamond-dust-icicles",
    eventKind: "StartsUsingExtra",
    match: { id: "9D06" },
    condition: ({ state }) => state.frost.icicles.length < 2,
    updateState: ({ event, state }) => {
      const dir = directionFromCenter(event.x, event.y);
      const [first] = state.frost.icicles;
      if (dir === null || (first !== undefined && rotate8(first, 4) !== dir)) {
        return state;
      }
      const icicles = [...state.frost.icicles, dir];
      icicles.sort((a, b) => knockbackOrder.indexOf(a) - knockbackOrder.indexOf(b));
      return { ...state, frost: { ...state.frost, icicles } };
    },
  },
  {
    id: "diamond-dust-frigid-stone",
    eventKind: "headMarker",
    match: { markerId: "0159" },
    condition: ({ state }) => state.frost.mechanic === "diamond",
    postRun: ({ event, state, world }) => {
      const { frigidTargets, icicles, kick } = state.frost;
      if (frigidTargets.length >= 4 || frigidTargets.includes(event.targetId)) {
        return undefined;
      }
      const targets = [...frigidTargets, event.targetId];
      const next = { ...state, frost: { ...state.frost, frigidTargets: targets } };
      if (targets.length !== 4) {
        return { state: next };
      }
      const puddle = targets.some(world.player.matches);
      const [first, second] = icicles;
      let side = "unknown";
      if (first !== undefined && second !== undefined) {
        side = isCardinal(first) === puddle ? "intercards" : "cardinals";
      }
      return {
        state: next,
        alerts: [
          callout("frigidStone", {
            values: { kick: kick ?? "unknown", side, assignment: puddle ? "dropPuddle" : "bait" },
          }),
        ],
      };
    },
  },
  {
    id: "heavenly-strike",
    eventKind: "ActionEffect",
    match: { abilityId: "9D07" },
    suppressMs: 1000,
    postRun: ({ state }) => {
      const [first, second] = state.frost.icicles;
      const durationMs = 3500;
      return {
        alerts: [
          first === undefined || second === undefined
            ? callout("global.knockback", { durationMs })
            : callout("heavenlyStrike", { durationMs, values: { first, second } }),
        ],
      };
    },
  },
  {
    id: "sinbound-holy-clone",
    eventKind: "StartsUsing",
    match: { abilityId: "9D10" },
    updateState: ({ event, state }) => ({
      ...state,
      frost: { ...state.frost, holyDirection: directionFromCenter(event.x, event.y) },
    }),
  },
  {
    id: "sinbound-holy-rotation",
    eventKind: "ActionEffect",
    match: { abilityId: "9D0F" },
    condition: isYou,
    delayMs: 1000,
    postRun: ({ event, state, context }) => {
      const player = directionFromCenter(event.targetSnapshot.x, event.targetSnapshot.y);
      if (player === null || state.frost.holyDirection === null) {
        return undefined;
      }
      const key = rotation(
        player,
        state.frost.holyDirection,
        readFuturesOptions(context.options).sinboundRotate,
      );
      return { alerts: [callout(key, { durationMs: 5000, severity: "info" })] };
    },
  },
  {
    id: "shining-armor",
    eventKind: "GainsEffect",
    match: { effectId: "8E1" },
    condition: ({ state }) => state.frost.mechanic === "diamond",
    suppressMs: 1000,
    alert: callout("lookAway", { severity: "alarm", countdownMs: 4900 }),
  },
  {
    id: "twin-silence-first",
    eventKind: "StartsUsing",
    match: { abilityId: stillnessIds },
    postRun: ({ context, event }) => {
      const stillness = event.abilityId === "9D01";
      if (!stillness && readFuturesOptions(context.options).sinboundRotate === "aacc") {
        return { alerts: [callout("stayFront", { severity: "info", durationMs: 2800 })] };
      }
      return {
        alerts: [callout(stillness ? "global.getBehind" : "global.goFront", { durationMs: 2800 })],
      };
    },
  },
  {
    id: "twin-silence-second",
    eventKind: "StartsUsing",
    match: { abilityId: stillnessIds },
    delayMs: 2900,
    postRun: ({ event }) => ({
      alerts: [callout(event.abilityId === "9D01" ? "global.goFront" : "global.getBehind")],
    }),
  },
  {
    id: "mirror-mirror-bait",
    eventKind: "StartsUsing",
    match: { source: frost, abilityId: "9D0B" },
    condition: ({ state }) => state.frost.mechanic === "mirror",
    delayMs: 1000,
    alert: callout("baitCleave"),
  },
  {
    id: "reflected-scythe-bait",
    eventKind: "StartsUsing",
    match: { abilityId: "9D0D" },
    delayMs: 5000,
    suppressMs: 1000,
    alert: callout("baitCleave"),
  },
  {
    id: "mirror-mirror-banish",
    eventKind: "StartsUsing",
    match: { abilityId: banishIds },
    condition: ({ state }) => state.frost.mechanic === "mirror",
    postRun: ({ event }) => {
      const key = event.abilityId === "9D1C" ? "global.stackWithPartner" : "global.spread";
      return { alerts: [callout(key, { severity: "info" })] };
    },
  },
  {
    id: "light-rampant-puddles",
    eventKind: "headMarker",
    match: { markerId: "0177" },
    condition: ({ state }) => state.frost.mechanic === "rampant",
    postRun: ({ event, state, world }) => {
      const { puddles } = state.frost;
      if (puddles.length >= 2 || puddles.some(({ id }) => id === event.targetId)) {
        return undefined;
      }
      const target = { id: event.targetId, name: event.target };
      const next = { ...state, frost: { ...state.frost, puddles: [...puddles, target] } };
      const [first] = puddles;
      if (first === undefined) {
        return { state: next };
      }
      if (world.player.matches(first.id) || world.player.matches(target.id)) {
        const other = world.player.matches(first.id) ? target.name : first.name;
        return { state: next, alerts: [callout("rampantPuddle", { values: { other } })] };
      }
      return {
        state: next,
        alerts: [callout("rampantTether", { values: { first: first.name, second: target.name } })],
      };
    },
  },
  {
    id: "light-rampant-middle-tower",
    eventKind: "ActionEffect",
    match: { source: "Holy Light", abilityId: "9D1B" },
    condition: ({ state }) => !state.frost.firstHolyLight,
    postRun: ({ state, world }) => {
      const next = { ...state, frost: { ...state.frost, firstHolyLight: true } };
      const count = lightsteeped(world);
      if (count === undefined) {
        return { state: next, alerts: [callout("middleTowerCheck")] };
      }
      const alert =
        count === 2
          ? callout("middleTowerSoak")
          : callout("middleTowerAvoid", { severity: "info" });
      return { state: next, alerts: [alert] };
    },
  },
  {
    id: "light-rampant-banish",
    eventKind: "StartsUsing",
    match: { source: frost, abilityId: banishIds },
    condition: ({ state }) => state.frost.mechanic === "rampant",
    delayMs: 500,
    postRun: ({ event, world }) => {
      const movement = event.abilityId === "9D1C" ? "stackWithPartner" : "spread";
      return {
        alerts: [
          lightsteeped(world) === 2
            ? callout("afterMiddleTower", { values: { movement } })
            : callout("global." + movement),
        ],
      };
    },
  },
  {
    id: "the-house-of-light",
    eventKind: "StartsUsing",
    match: { source: frost, abilityId: "9CFD" },
    alert: callout("global.protean"),
  },
  {
    id: "absolute-zero",
    eventKind: "StartsUsing",
    match: { source: frost, abilityId: "9D20" },
    delayMs: 4000,
    response: responses.bigAoe(),
  },
  {
    id: "ice-veil-vulnerable",
    eventKind: "LosesEffect",
    match: { target: "Ice Veil", effectId: "307" },
    alert: callout("targetVeil", { severity: "info" }),
  },
  {
    id: "junction-raidwide",
    eventKind: "WasDefeated",
    match: { target: "Ice Veil" },
    delayMs: 5000,
    response: responses.bigAoe(),
  },
] satisfies EncounterTriggers<State>;

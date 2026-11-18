import {
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  beforeEffectExpires,
  callout,
  direction8,
  directions8,
  isYou,
  responses,
  rotate8,
} from "$src/content/api";

import { endOracleMechanic, oracle } from "./oracle-phase";
import { readFuturesOptions } from "./settings";
import type { RelativityDebuff, RelativityState, State } from "./state";

type Role = "dps" | "support";
type Movement = "middle" | "assigned" | "middleAssigned" | "outsideAssigned";
type Instruction = readonly [
  action: "fire" | "stack" | "rewind" | "bait" | "avoid",
  movement: Movement,
];
type Rotation = readonly [
  Instruction,
  Instruction,
  Instruction,
  Instruction,
  Instruction,
  Instruction,
];

const stack = ["stack", "middle"] as const;
const fire = ["fire", "assigned"] as const;
const bait = ["bait", "assigned"] as const;
const avoid = ["avoid", "middle"] as const;
const rewindIn = ["rewind", "middleAssigned"] as const;
const rewindOut = ["rewind", "outsideAssigned"] as const;
const plans = {
  shortFire: [fire, rewindOut, stack, bait, stack, avoid],
  mediumFireDps: [stack, rewindIn, fire, avoid, stack, bait],
  mediumFireSupport: [stack, rewindOut, fire, avoid, stack, bait],
  longFire: [stack, bait, stack, rewindIn, fire, avoid],
  iceDps: [stack, bait, stack, rewindIn, stack, avoid],
  iceSupport: [stack, rewindOut, stack, bait, stack, avoid],
} as const satisfies Record<string, Rotation>;

function roleGroup(world: RuleContext["world"], id: string): Role | null {
  const role = world.player.matches(id) ? world.player.role() : world.actor(id).role();
  if (role === undefined) {
    return null;
  }
  return role === "dps" ? "dps" : "support";
}

function relativityDebuff(effectId: string, durationMs: number): RelativityDebuff {
  if (effectId === "99E") {
    return "ice";
  }
  if (durationMs < 12000) {
    return "shortFire";
  }
  return durationMs < 22000 ? "mediumFire" : "longFire";
}

function relativityNorth(state: RelativityState): Direction8 | undefined {
  const directions = new Set(state.yellow.map((id) => state.lights[id]));
  if (directions.size !== 3 || directions.has(undefined)) {
    return undefined;
  }
  // Relative north is between the two arms of the yellow Y.
  const [north, ambiguous] = directions8.filter(
    (dir) => directions.has(rotate8(dir, -1)) && directions.has(rotate8(dir, 1)),
  );
  return ambiguous === undefined ? north : undefined;
}

const relativePlacements: Record<Role, Record<RelativityDebuff, readonly number[]>> = {
  dps: { shortFire: [3, 5], mediumFire: [2], longFire: [4], ice: [4] },
  support: { shortFire: [0], mediumFire: [6], longFire: [1, 7], ice: [0] },
};

function instruction(debuff: RelativityDebuff, role: Role | null, step: number) {
  if (debuff === "ice") {
    if (role === null && (step === 1 || step === 3)) {
      return undefined;
    }
    return (role === "dps" ? plans.iceDps : plans.iceSupport)[step];
  }
  if (debuff === "mediumFire") {
    return (role === "dps" ? plans.mediumFireDps : plans.mediumFireSupport)[step];
  }
  return plans[debuff][step];
}

function relativityPosition(
  movement: Movement,
  role: Role | null,
  debuff: RelativityDebuff,
  state: RelativityState,
) {
  if (movement === "middle") {
    return { key: "relativityMiddle", values: {} };
  }
  const north = relativityNorth(state);
  if (role === null || north === undefined) {
    return { key: "relativityActionOnly", values: {} };
  }
  const [first, second] = relativePlacements[role][debuff].map((offset) => rotate8(north, offset));
  if (first === undefined) {
    return { key: "relativityActionOnly", values: {} };
  }
  const qualifier = movement === "middleAssigned" ? "middle" : "outside";
  if (movement === "assigned") {
    return second === undefined
      ? { key: "relativityAssigned", values: { first } }
      : { key: "relativityAssignedPair", values: { first, second } };
  }
  return second === undefined
    ? { key: "relativityQualified", values: { first, qualifier } }
    : { key: "relativityQualifiedPair", values: { first, second, qualifier } };
}

function relativityStep(delayMs: number, step: number): EncounterTrigger<State> {
  return {
    id: "relativity-step-" + (step + 1),
    eventKind: "GainsEffect",
    match: { effectId: "9A0" },
    condition: (context) => context.state.oracle === "relativity" && isYou(context),
    suppressMs: 35000,
    delayMs,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ event, state, world, context }) => {
      const debuff = state.relativity.debuffs[event.targetId]?.debuff;
      if (debuff === undefined) {
        return undefined;
      }
      const role = roleGroup(world, event.targetId);
      const details = instruction(debuff, role, step);
      if (details === undefined) {
        return undefined;
      }
      const [action, movement] = details;
      const directional = readFuturesOptions(context.options).ultimateRel === "yNorthDPSEast";
      const { key, values } = directional
        ? relativityPosition(movement, role, debuff, state.relativity)
        : { key: "relativityActionOnly", values: {} };
      return {
        alerts: [
          callout(key, { values: { ...values, action }, durationMs: step === 0 ? 7000 : 3000 }),
        ],
      };
    },
  };
}

export const relativityTriggers: EncounterTriggers<State> = [
  {
    id: "ultimate-relativity-raidwide",
    eventKind: "StartsUsing",
    match: { abilityId: "9D4A", source: oracle },
    delayMs: 4000,
    response: responses.bigAoe(),
  },
  {
    id: "relativity-debuffs",
    eventKind: "GainsEffect",
    match: { effectId: ["997", "99E"] },
    condition: ({ state }) => state.oracle === "relativity",
    postRun: ({ event, state, world }) => {
      const collected = state.relativity.debuffs;
      if (Object.hasOwn(collected, event.targetId) || Object.keys(collected).length >= 8) {
        return undefined;
      }
      const entry = {
        name: event.target,
        debuff: relativityDebuff(event.effectId, event.durationMs),
      };
      const debuffs = { ...collected, [event.targetId]: entry };
      const next = { ...state, relativity: { ...state.relativity, debuffs } };
      const player = world.player.id;
      const local = player === undefined ? undefined : debuffs[player];
      if (Object.keys(debuffs).length !== 8 || local === undefined || player === undefined) {
        return { state: next };
      }
      const role = roleGroup(world, player);
      const shares =
        (role === "dps" && local.debuff === "shortFire") ||
        (role === "support" && local.debuff === "longFire");
      const other = shares
        ? Object.entries(debuffs).find(
            ([id, record]) =>
              record.debuff === local.debuff &&
              !world.player.matches(id) &&
              roleGroup(world, id) === role,
          )?.[1]?.name
        : undefined;
      return {
        state: next,
        alerts: [
          callout(other === undefined ? "relativityDebuff" : "relativityDebuffPartner", {
            severity: "info",
            durationMs: 8000,
            values:
              other === undefined ? { debuff: local.debuff } : { debuff: local.debuff, other },
          }),
        ],
      };
    },
  },
  {
    id: "relativity-hourglass",
    eventKind: "AddedCombatant",
    match: { npcBaseId: "17832" },
    condition: ({ state }) => state.oracle === "relativity",
    updateState: ({ state, event }) => {
      if (typeof event.x !== "number" || typeof event.y !== "number") {
        return state;
      }
      const bearing = bearingRadians({ x: 100, y: 100 }, { x: event.x, y: event.y });
      if (bearing === undefined) {
        return state;
      }
      const lights = { ...state.relativity.lights, [event.id]: direction8(bearing) };
      return { ...state, relativity: { ...state.relativity, lights } };
    },
  },
  {
    id: "relativity-yellow-hourglass",
    eventKind: "Tether",
    match: { id: "0086" },
    condition: ({ state, event }) =>
      state.oracle === "relativity" &&
      state.relativity.yellow.length < 3 &&
      !state.relativity.yellow.includes(event.sourceId),
    updateState: ({ state, event }) => ({
      ...state,
      relativity: { ...state.relativity, yellow: [...state.relativity.yellow, event.sourceId] },
    }),
  },
  ...[4000, 11000, 16000, 21000, 26000, 31000].map(relativityStep),
  {
    id: "relativity-rewind-gaze",
    eventKind: "GainsEffect",
    match: { effectId: "994" },
    condition: (context) => context.state.oracle === "relativity" && isYou(context),
    delayMs: beforeEffectExpires(4000),
    task: { cancelOn: endOracleMechanic },
    alert: callout("lookAway", { severity: "alarm", durationMs: 4000, countdownMs: 4000 }),
  },
];

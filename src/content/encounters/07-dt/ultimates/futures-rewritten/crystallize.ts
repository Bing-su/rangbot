import {
  type Direction8,
  type RuleContext,
  bearingRadians,
  beforeEffectExpires,
  callout,
  direction8,
  isCardinal,
  isYou,
  responses,
  rotate8,
} from "$src/content/api";
import { hasCoordinate } from "$src/content/geometry";

import { endOracleMechanic, oracle } from "./oracle-phase";
import type { CrystallizeStrategy, Triggers } from "./settings";
import type { CrystallizeEffect, CrystallizeState, State } from "./state";

const effects = new Map<string, CrystallizeEffect>([
  ["CBF", "red"],
  ["CC0", "blue"],
  ["99E", "ice"],
  ["99F", "wind"],
  ["99D", "water"],
  ["996", "unholy"],
  ["99C", "eruption"],
]);
const effectIds = ["CBF", "CC0", "99E", "99F", "99D", "996", "99C"] as const;
type RedRole = "redIce" | "redWind";
type BlueRole = "blueIce" | "blueWater" | "blueUnholy" | "blueEruption";
type Role = RedRole | BlueRole;
type World = RuleContext["world"];
type Alert = ReturnType<typeof callout>;
const crystallizeActive = ({ state }: { state: Pick<State, "oracle"> }) =>
  state.oracle === "crystallize";
const center = { x: 100, y: 100 };
const namedEffects = [
  ["wind", "redWind"],
  ["water", "blueWater"],
  ["unholy", "blueUnholy"],
  ["eruption", "blueEruption"],
] as const;

function ctRole(observed: readonly CrystallizeEffect[]): Role | undefined {
  const [assignment, ambiguous] = namedEffects.filter(([effect]) => observed.includes(effect));
  if (assignment !== undefined) {
    return ambiguous === undefined ? assignment[1] : undefined;
  }
  if (!observed.includes("ice")) {
    return undefined;
  }
  const blue = observed.includes("blue");
  if (blue === observed.includes("red")) {
    return undefined;
  }
  return blue ? "blueIce" : "redIce";
}

function localRole(world: World, state: CrystallizeState): Role | undefined {
  const player = world.player.id;
  if (player === undefined) {
    return undefined;
  }
  return ctRole(state.effects[player]?.effects ?? []);
}

function redPartner(world: World, state: CrystallizeState, role: RedRole) {
  const [partner, ambiguous] = Object.entries(state.effects).filter(
    ([id, record]) => !world.player.matches(id) && ctRole(record.effects) === role,
  );
  return ambiguous === undefined ? partner : undefined;
}

function positionDir(
  x: number | "" | undefined,
  y: number | "" | undefined,
): Direction8 | undefined {
  if (!hasCoordinate(x) || !hasCoordinate(y) || (x === 0 && y === 0)) {
    return undefined;
  }
  const bearing = bearingRadians(center, { x, y });
  return bearing === undefined ? undefined : direction8(bearing);
}

function eastOnRed(world: World, partnerId: string | undefined): boolean | undefined {
  const role = world.player.role();
  const other = world.actor(partnerId).role();
  if (role === undefined || other === undefined || role === other) {
    return undefined;
  }
  return role === "dps" || (role === "tank" && other === "healer");
}

function redStart(
  world: World,
  state: CrystallizeState,
  role: RedRole,
  spread: "NE" | "NW",
): Alert {
  const east = eastOnRed(world, redPartner(world, state, role)?.[0]);
  const durationMs = 9000;
  if (role === "redWind") {
    if (east === undefined) {
      return callout("ctRedWindBoth", { durationMs });
    }
    return callout("ctDirection", { durationMs, values: { direction: east ? "SE" : "SW" } });
  }
  if (east === undefined) {
    return callout("ctRedIceBoth", { durationMs, values: { stack: rotate8(spread, 4) } });
  }
  const sameSide = east === (spread === "NE");
  return callout("ctRedIceStart", {
    durationMs,
    values: { direction: east ? "E" : "W", followup: sameSide ? "north" : "south" },
  });
}

function startAdvice(
  world: World,
  state: CrystallizeState,
  strategy: CrystallizeStrategy,
): Alert | undefined {
  if (state.startShown || strategy !== "earlyPopSouth") {
    return undefined;
  }
  const directions = new Set(state.purple.map((id) => state.hourglasses[id]));
  const east = directions.has("NE");
  const west = directions.has("NW");
  const role = localRole(world, state);
  if (role === undefined || east === west) {
    return undefined;
  }
  const spread = east ? "NE" : "NW";
  if (role === "redIce" || role === "redWind") {
    return redStart(world, state, role, spread);
  }
  return callout("ctBlueStart", {
    durationMs: 9000,
    values: {
      movement: role === "blueEruption" ? "spread" : "stack",
      direction: role === "blueEruption" ? spread : rotate8(spread, 4),
    },
  });
}

function observeStart(
  world: World,
  state: State,
  next: CrystallizeState,
  strategy: CrystallizeStrategy,
) {
  const alert = startAdvice(world, next, strategy);
  return alert === undefined
    ? { state: { ...state, crystallize: next } }
    : { state: { ...state, crystallize: { ...next, startShown: true } }, alerts: [alert] };
}

const cleanseSpots = {
  blueWater: "SE",
  blueUnholy: "E",
  blueEruption: "W",
  blueIce: "SW",
} satisfies Record<BlueRole, Direction8>;

function tidalIntersection([first, second]: readonly Direction8[]): Direction8 | undefined {
  if (first === undefined || second === undefined) {
    return undefined;
  }
  for (const offset of [-1, 1]) {
    const middle = rotate8(first, offset);
    if (rotate8(middle, offset) === second && !isCardinal(middle)) {
      return middle;
    }
  }
  return undefined;
}

export const crystallizeTriggers: Triggers = [
  {
    id: "crystallize-time",
    eventKind: "StartsUsing",
    match: { abilityId: "9D6A", source: oracle },
    delayMs: 3000,
    task: { cancelOn: endOracleMechanic },
    response: responses.bigAoe({ durationMs: 7000 }),
  },
  {
    id: "crystallize-collect-effects",
    eventKind: "GainsEffect",
    match: { effectId: effectIds },
    condition: crystallizeActive,
    postRun: ({ event, state, world, context }) => {
      const effect = effects.get(event.effectId);
      const observed = state.crystallize.effects[event.targetId]?.effects ?? [];
      if (effect === undefined || observed.includes(effect)) {
        return undefined;
      }
      const entries = {
        ...state.crystallize.effects,
        [event.targetId]: { name: event.target, effects: [...observed, effect] },
      };
      return observeStart(
        world,
        state,
        { ...state.crystallize, effects: entries },
        context.options.ct,
      );
    },
  },
  {
    id: "crystallize-initial-debuff",
    eventKind: "GainsEffect",
    match: { effectId: effectIds },
    condition: crystallizeActive,
    suppressMs: 1000,
    delayMs: 400,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ state, world }) => {
      const role = localRole(world, state.crystallize) ?? "unknown";
      const appearance = { severity: "info", durationMs: 8000 } as const;
      const partner =
        role === "redIce" || role === "redWind"
          ? redPartner(world, state.crystallize, role)?.[1].name
          : undefined;
      return {
        alerts: [
          partner === undefined
            ? callout("ctDebuff", { ...appearance, values: { role } })
            : callout("ctDebuffPartner", { ...appearance, values: { role, partner } }),
        ],
      };
    },
  },
  {
    id: "crystallize-hourglass",
    eventKind: "AddedCombatant",
    match: { npcBaseId: "17837" },
    condition: crystallizeActive,
    postRun: ({ event, state, world, context }) => {
      const direction = positionDir(event.x, event.y);
      if (direction === undefined) {
        return undefined;
      }
      const hourglasses = { ...state.crystallize.hourglasses, [event.id]: direction };
      return observeStart(world, state, { ...state.crystallize, hourglasses }, context.options.ct);
    },
  },
  {
    id: "crystallize-purple-hourglass",
    eventKind: "Tether",
    match: { id: "0085" },
    condition: ({ state, event }) =>
      crystallizeActive({ state }) &&
      state.crystallize.purple.length < 2 &&
      !state.crystallize.purple.includes(event.sourceId),
    postRun: ({ event, state, world, context }) => {
      const purple = [...state.crystallize.purple, event.sourceId];
      return observeStart(world, state, { ...state.crystallize, purple }, context.options.ct);
    },
  },
  {
    id: "crystallize-cleanse",
    eventKind: "ActionEffect",
    match: { abilityId: "9D55" },
    condition: crystallizeActive,
    suppressMs: 1000,
    delayMs: 2000,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ state, world, context }) => {
      const role = localRole(world, state.crystallize);
      const appearance = { severity: "info", durationMs: 8000 } as const;
      if (role === undefined) {
        return undefined;
      }
      if (role === "redIce" || role === "redWind") {
        return { alerts: [callout("ctAvoidCleanse", appearance)] };
      }
      if (context.options.ct === "earlyPopSouth") {
        return {
          alerts: [
            callout("ctCleanseSpot", { ...appearance, values: { direction: cleanseSpots[role] } }),
          ],
        };
      }
      return { alerts: [callout("ctCleanse", appearance)] };
    },
  },
  {
    id: "crystallize-tidal-light",
    eventKind: "StartsUsing",
    match: { abilityId: "9D3B" },
    condition: ({ state }) => crystallizeActive({ state }) && state.crystallize.tidal.length < 2,
    updateState: ({ event, state }) => {
      const direction = positionDir(event.x, event.y);
      if (direction === undefined || state.crystallize.tidal.includes(direction)) {
        return state;
      }
      return {
        ...state,
        crystallize: { ...state.crystallize, tidal: [...state.crystallize.tidal, direction] },
      };
    },
  },
  {
    id: "crystallize-drop-rewind",
    eventKind: "GainsEffect",
    match: { effectId: "1070" },
    condition: (context) => crystallizeActive(context) && isYou(context),
    delayMs: beforeEffectExpires(8000),
    task: { cancelOn: endOracleMechanic },
    postRun: ({ state }) => {
      const direction = tidalIntersection(state.crystallize.tidal);
      const appearance = { countdownMs: 8000 };
      return {
        alerts: [
          direction === undefined
            ? callout("ctRewind", appearance)
            : callout("ctRewindDirection", { ...appearance, values: { direction } }),
        ],
      };
    },
  },
  {
    id: "crystallize-spirit-taker",
    eventKind: "GainsEffect",
    match: { effectId: "994" },
    condition: (context) => crystallizeActive(context) && isYou(context),
    alert: callout("ctSpreadAvoidCrystal"),
  },
];

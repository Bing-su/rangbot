import {
  type ActorReference,
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  bearingRadians,
  callout,
  direction8,
  directions8,
  headingBearingRadians,
  isYou,
  memoryNpcId,
  memoryNumber,
  memoryPosition,
  responses,
  rotate8,
} from "$src/content/api";

import { endOracleMechanic, oracle } from "./oracle-phase";
import { futuresParty } from "./party";
import { readFuturesOptions } from "./settings";
import type { ApocalypseState, State, WaterDuration } from "./state";

type World = RuleContext["world"];
type Pair = readonly [Direction8, Direction8];
const center = { x: 100, y: 100 };
const positionFreshness = { maxAgeMs: 750 };
const isApocalypse = ({ state }: { state: Pick<State, "oracle"> }) => state.oracle === "apocalypse";

function side(x: number | "" | undefined): ApocalypseState["originalSide"] {
  if (typeof x !== "number" || x === center.x) {
    return null;
  }
  return x > center.x ? "east" : "west";
}

function observedX(world: World, id: string) {
  const sample = world.actorPosition(id, positionFreshness);
  return sample.kind === "available" ? sample.observation.event.x : undefined;
}

function waterDuration(durationMs: number): WaterDuration {
  if (durationMs < 11000) {
    return "short";
  }
  return durationMs < 30000 ? "medium" : "long";
}

function isSwapped(state: ApocalypseState): boolean {
  return (
    state.originalSide !== null &&
    state.firstStackSide !== null &&
    state.originalSide !== state.firstStackSide
  );
}

function waterAssignment(state: ApocalypseState, world: World) {
  const id = world.player.id;
  if (id === undefined) {
    return undefined;
  }
  const me = state.debuffs[id];
  if (me !== undefined) {
    const [partner, ambiguous] = Object.entries(state.debuffs).filter(
      ([actorId, record]) => !world.player.matches(actorId) && record.duration === me.duration,
    );
    return {
      duration: me.duration,
      partner: ambiguous === undefined ? partner?.[1]?.name : undefined,
    };
  }
  const unmarked = futuresParty(world)?.filter(
    ({ id: member }) => state.debuffs[member] === undefined,
  );
  if (unmarked?.length !== 2) {
    return undefined;
  }
  const partner = unmarked.find((member) => !world.player.matches(member.id));
  return { duration: "none", partner: partner?.name ?? undefined };
}

function oppositePair(start: Direction8): Pair {
  const opposing = rotate8(start, 4);
  return directions8.indexOf(start) < directions8.indexOf(opposing)
    ? [start, opposing]
    : [opposing, start];
}

function safePair(state: ApocalypseState, steps: number): Pair | undefined {
  if (state.start === null || state.rotation === null) {
    return undefined;
  }
  return oppositePair(rotate8(state.start, -steps * state.rotation));
}

function apocalypseGeometry(state: ApocalypseState, x: number, y: number, heading: number) {
  const facing = direction8(headingBearingRadians(heading));
  if (Math.round(x) === center.x && Math.round(y) === center.y) {
    return state.start === null ? { ...state, start: facing } : state;
  }
  if (state.rotation !== null) {
    return state;
  }
  const bearing = bearingRadians(center, { x, y });
  if (bearing === undefined) {
    return state;
  }
  const placement = direction8(bearing);
  const delta = (directions8.indexOf(facing) - directions8.indexOf(placement) + 8) % 8;
  if (delta === 0 || delta === 4) {
    return state;
  }
  return { ...state, rotation: delta < 4 ? (1 as const) : (-1 as const) };
}

const initialSide = {
  id: "apocalypse-original-side",
  eventKind: "GainsEffect",
  match: { effectId: "99D" },
  condition: isApocalypse,
  suppressMs: 1000,
  task: { cancelOn: endOracleMechanic },
  capture: ({ world }) => ({ player: world.player.reference }),
  guard: ({ capture, world }) => world.player.matchesReference(capture.player),
  request: ({ capture, world }) => {
    const player = capture.player;
    return player === null || observedX(world, player.id) !== undefined
      ? undefined
      : { actorIds: [player.id], ...positionFreshness, timeoutMs: 750 };
  },
  postRun: ({ capture, world, query, state }) => {
    const player = capture.player;
    if (player === null || state.apocalypse.originalSide !== null) {
      return undefined;
    }
    const x =
      query?.kind === "positions"
        ? query.positions.find((position) => world.player.matches(position.actorId))?.x
        : observedX(world, player.id);
    return { state: { ...state, apocalypse: { ...state.apocalypse, originalSide: side(x) } } };
  },
} satisfies EncounterTrigger<State, { player: ActorReference | null }>;

function isApocalypseActor({ event, state }: RuleContext<"CombatantMemory", State>): boolean {
  return state.oracle === "apocalypse" && memoryNpcId(event) === "1EB0FF";
}

export const apocalypseTriggers = [
  initialSide,
  {
    id: "apocalypse-dark-water",
    eventKind: "GainsEffect",
    match: { effectId: "99D" },
    condition: isApocalypse,
    postRun: ({ event, state, world, nowMs }) => {
      const apocalypse = state.apocalypse;
      if (
        Object.hasOwn(apocalypse.debuffs, event.targetId) ||
        Object.keys(apocalypse.debuffs).length >= 6
      ) {
        return undefined;
      }
      const duration = waterDuration(event.durationMs);
      const next = {
        ...apocalypse,
        firstStackMs:
          apocalypse.firstStackMs ?? (duration === "short" ? nowMs + event.durationMs : null),
        debuffs: { ...apocalypse.debuffs, [event.targetId]: { name: event.target, duration } },
      };
      const nextState = { ...state, apocalypse: next };
      if (Object.keys(next.debuffs).length < 6) {
        return { state: nextState };
      }
      const assignment = waterAssignment(next, world);
      if (assignment === undefined) {
        return { state: nextState };
      }
      const { duration: ownDuration, partner } = assignment;
      return {
        state: nextState,
        alerts: [
          callout(partner === undefined ? "apocWater" : "apocWaterPartner", {
            severity: "info",
            durationMs: 6000,
            values:
              partner === undefined
                ? { duration: ownDuration }
                : { duration: ownDuration, partner },
          }),
        ],
      };
    },
  },
  {
    id: "apocalypse-first-stack-side",
    eventKind: "ActionEffect",
    match: { abilityId: "9D4F" },
    condition: (context) => isApocalypse(context) && isYou(context),
    updateState: ({ event, state, nowMs }) => {
      const { firstStackMs, firstStackSide } = state.apocalypse;
      // Later stacks must not stand in for a missed first stack.
      if (
        firstStackSide !== null ||
        firstStackMs === null ||
        Math.abs(nowMs - firstStackMs) > 2500
      ) {
        return state;
      }
      return {
        ...state,
        apocalypse: { ...state.apocalypse, firstStackSide: side(event.targetSnapshot.x) },
      };
    },
  },
  {
    id: "apocalypse-collect-spawns",
    eventKind: "CombatantMemory",
    match: { change: "Add" },
    condition: isApocalypseActor,
    updateState: ({ event, state }) => {
      const location = memoryPosition(event);
      const heading = memoryNumber(event, "Heading");
      if (location === undefined || heading === undefined) {
        return state;
      }
      return {
        ...state,
        apocalypse: apocalypseGeometry(state.apocalypse, location.x, location.y, heading),
      };
    },
  },
  {
    id: "apocalypse-safe-preview",
    eventKind: "CombatantMemory",
    match: { change: "Add" },
    condition: isApocalypseActor,
    suppressMs: 1000,
    delayMs: 900,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ state }) => {
      const pair = safePair(state.apocalypse, 1);
      if (pair === undefined) {
        return undefined;
      }
      return {
        alerts: [
          callout("apocPreview", {
            severity: "info",
            durationMs: 8200,
            speechKey: undefined,
            values: { first: pair[0], second: pair[1] },
          }),
        ],
      };
    },
  },
  {
    id: "apocalypse-safe",
    eventKind: "CombatantMemory",
    match: { change: "Add" },
    condition: isApocalypseActor,
    suppressMs: 1000,
    delayMs: 9200,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ state, world, context }) => {
      const safe = safePair(state.apocalypse, 1);
      const rotation = state.apocalypse.rotation;
      if (safe === undefined || rotation === null) {
        return undefined;
      }
      const [first, second] = safe;
      const towardFirst = rotate8(first, -rotation);
      const towardSecond = rotate8(second, -rotation);
      const appearance = { severity: "info", durationMs: 11000 } as const;
      const role = world.player.role();
      if (role !== undefined && readFuturesOptions(context.options).apoc === "dpsNE-CW") {
        const firstIsDps = ["NE", "E", "SE", "S"].includes(first);
        const useFirst = firstIsDps === (role === "dps");
        return {
          alerts: [
            callout("apocSafeSide", {
              ...appearance,
              values: {
                safe: useFirst ? first : second,
                toward: useFirst ? towardFirst : towardSecond,
              },
            }),
          ],
        };
      }
      return {
        alerts: [
          callout("apocSafeBoth", {
            ...appearance,
            values: { first, second, towardFirst, towardSecond },
          }),
        ],
      };
    },
  },
  {
    id: "apocalypse-first-stacks",
    eventKind: "GainsEffect",
    match: { effectId: "99D" },
    condition: isApocalypse,
    suppressMs: 1000,
    delayMs: 6000,
    task: { cancelOn: endOracleMechanic },
    alert: callout("apocStackThenSpread", { durationMs: 3500 }),
  },
  {
    id: "apocalypse-spirit-taker",
    eventKind: "GainsEffect",
    match: { effectId: "99D" },
    condition: isApocalypse,
    suppressMs: 1000,
    delayMs: 9800,
    task: { cancelOn: endOracleMechanic },
    response: responses.spread({ durationMs: 2000 }),
  },
  {
    id: "apocalypse-second-stacks",
    eventKind: "ActionEffect",
    match: { abilityId: "9D52", source: oracle },
    condition: isApocalypse,
    suppressMs: 1000,
    delayMs: 1000,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ state }) => ({
      alerts: [
        isSwapped(state.apocalypse)
          ? callout("apocStacksSwapped")
          : callout("global.stacks", { severity: "info" }),
      ],
    }),
  },
  {
    id: "apocalypse-tank-jump-bait",
    eventKind: "StartsUsing",
    match: { abilityId: "9CF5", source: oracle },
    condition: (context) => isApocalypse(context) && context.world.player.isRole("tank"),
    delayMs: 3000,
    task: { cancelOn: endOracleMechanic },
    postRun: ({ state }) => {
      const bait = safePair(state.apocalypse, 2);
      return bait === undefined
        ? undefined
        : {
            alerts: [
              callout("apocBait", {
                severity: "info",
                durationMs: 2000,
                values: { first: bait[0], second: bait[1] },
              }),
            ],
          };
    },
  },
  {
    id: "darkest-dance",
    eventKind: "ActionEffect",
    match: { abilityId: "9CF5", source: oracle },
    suppressMs: 1000,
    postRun: ({ state }) => ({
      alerts: [
        callout(isSwapped(state.apocalypse) ? "apocKnockbackSwapped" : "apocKnockback", {
          durationMs: 7000,
        }),
      ],
    }),
  },
] satisfies EncounterTriggers<State>;

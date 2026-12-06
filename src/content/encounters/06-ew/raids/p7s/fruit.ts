import {
  type ActorReference,
  type EncounterDefinition,
  type EncounterTrigger,
  type Point2,
  type RuleContext,
  bearingRadians,
  callout,
  direction8,
  isYou,
  positionEvidence,
} from "$src/content/api";
import { sortBy } from "es-toolkit";

import { type Harvest, type State, source } from "./state";

type Platform = "left" | "right" | "south";
const platforms = ["right", "left", "south"] as const;
const platformByDirection = new Map<string, Platform>([
  ["NW", "left"],
  ["W", "left"],
  ["NE", "right"],
  ["E", "right"],
  ["S", "south"],
]);
const warPlatforms = new Map([
  ["N+SE", "right"],
  ["N+SW", "left"],
  ["SE+SW", "south"],
]);
const harvestByCast = new Map<string, Harvest>([
  ["7A4F", "famine"],
  ["7A50", "death"],
  ["7A51", "war"],
]);
const tetherIds = ["0001", "0006", "0039", "0011"] as const;
export type HarvestGroup = { harvestTethers: "Tether" };
const queryTiming = { maxAgeMs: 500, timeoutMs: 500 };
const center = { x: 100, y: 100 };
const eggWaves = new Set([1, 4, 6, 7, 8, 9, 10]);

function octant(position: Point2) {
  const angle = bearingRadians(center, position);
  return angle === undefined ? undefined : direction8(angle);
}

function platformOf(position: Point2) {
  const direction = octant(position);
  return direction === undefined ? undefined : platformByDirection.get(direction);
}

function birdPlatforms(number: number, left: Point2, right: Point2) {
  if (number === 1) {
    const north = left.y < right.y ? left : right;
    return callout("platform", { values: { side: north.x < 100 ? "left" : "right" } });
  }
  const leftPlatform = platformOf(left);
  const rightPlatform = platformOf(right);
  const remaining = platforms.filter((p) => p !== leftPlatform && p !== rightPlatform);
  const [location] = remaining;
  if (location === undefined || remaining.length !== 1) {
    return undefined;
  }
  if (number === 7) {
    return callout("platform", { severity: "info", values: { side: location } });
  }
  return callout(number === 8 ? "famineOrientation" : "deathOrientation", {
    severity: "info",
    values: { location },
  });
}

function bullPlatforms(number: number, bull: Point2) {
  const location = platformOf(bull);
  if (location === undefined) {
    return undefined;
  }
  if (number === 4) {
    return callout("orientation", { severity: "info", values: { location } });
  }
  const [platform1, platform2] = platforms.filter((p) => p !== location);
  if (platform1 === undefined || platform2 === undefined) {
    return undefined;
  }
  return callout("twoPlatforms", { severity: "info", values: { platform1, platform2 } });
}

function eggPositions(
  { state, world }: Pick<RuleContext<"ActionExecution", State>, "state" | "world">,
  wave: number,
) {
  if (!eggWaves.has(wave)) {
    return [];
  }
  const live = state.eggs.filter((actor) => world.actor(actor.id).matchesReference(actor));
  const eggs = sortBy(live, [(egg) => Number.parseInt(egg.id, 16)]);
  if (eggs.length < 13) {
    return [];
  }
  if (wave === 4 || wave === 6) {
    return eggs.slice(12, 13);
  }
  return wave === 10 ? eggs.slice(4, 6) : eggs.slice(8, 10);
}

const forbiddenFruit = {
  id: "forbidden-fruit",
  eventKind: "ActionExecution",
  match: { abilityId: "7811", source },
  updateState: ({ state }) => ({
    ...state,
    fruit: state.fruit + 1,
  }),
  capture: (context) => ({
    wave: context.state.fruit,
    eggs: eggPositions(context, context.state.fruit),
  }),
  delayMs: 500,
  guard: ({ capture, state }) => capture.wave === state.fruit,
  request: ({ capture, nowMs }) =>
    capture.eggs.length === 0
      ? undefined
      : {
          actorIds: capture.eggs.map((egg) => egg.id),
          notBeforeMs: nowMs,
          ...queryTiming,
        },
  postRun: ({ capture, world, query }) => {
    const { wave, eggs } = capture;
    if (!eggWaves.has(wave)) {
      return {};
    }
    const [first, second] = eggs.map((actor) => positionEvidence(world, actor, queryTiming, query));
    if (first === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    if (wave === 4 || wave === 6) {
      const alert = bullPlatforms(wave, first);
      return alert === undefined ? { diagnostic: "insufficientEvidence" } : { alerts: [alert] };
    }
    if (second === undefined) {
      return { diagnostic: "insufficientEvidence" };
    }
    if (wave === 10) {
      const firstDir = octant(first);
      const secondDir = octant(second);
      const location =
        warPlatforms.get(`${firstDir}+${secondDir}`) ??
        warPlatforms.get(`${secondDir}+${firstDir}`);
      return location === undefined
        ? { diagnostic: "insufficientEvidence" }
        : { alerts: [callout("warOrientation", { severity: "info", values: { location } })] };
    }
    const alert = birdPlatforms(wave, first, second);
    return alert === undefined ? { diagnostic: "insufficientEvidence" } : { alerts: [alert] };
  },
} satisfies EncounterTrigger<State, { wave: number; eggs: readonly ActorReference[] }>;

function collectingTethers({ state, localState }: RuleContext<"Tether", State>) {
  return localState.closed !== 1 && (state.harvest !== null || state.fruit === 4);
}

function localTetherKey(id: string, harvest: Harvest | null) {
  switch (id) {
    case "0006":
      return "bullTether";
    case "0011":
      return "warBirdTether";
    default:
      return harvest === "famine" ? "famineMinotaurTether" : "minotaurTether";
  }
}

function untetheredCallout({ state, localState, world }: RuleContext<"Tether", State>) {
  const playerId = world.player.id;
  if (playerId === undefined || localState[`target:${playerId}`] === 1) {
    return undefined;
  }
  // The fourth Fruit has six assigned players. Famine has four.
  const assignmentCount = localState.targetCount;
  if (state.harvest === "famine" && assignmentCount === 4) {
    return callout("famineNoTether");
  }
  if (state.harvest === null && assignmentCount === 6) {
    return callout("noTether", { severity: "info" });
  }
  return undefined;
}

function finishTetherCollection(context: RuleContext<"Tether", State>, deadline: "warn" | "close") {
  const { localState, world } = context;
  if (localState.closed === 1) {
    return {};
  }
  const alert = untetheredCallout(context);
  if (alert === undefined && deadline === "warn") {
    return {};
  }
  return {
    localState: { ...localState, closed: 1 },
    alerts: alert === undefined ? [] : [alert],
    diagnostic: world.player.id === undefined ? ("insufficientEvidence" as const) : undefined,
  };
}

export const fruitTriggers = [
  {
    id: "record-egg",
    eventKind: "AddedCombatant",
    match: { name: "Forbidden Fruit" },
    updateState: ({ state, event, world }) => {
      const actor = world.actor(event.id).reference;
      if (actor === null) {
        return state;
      }
      return { ...state, eggs: [...state.eggs.filter((egg) => egg.id !== actor.id), actor] };
    },
  },
  forbiddenFruit,
  {
    id: "harvest-start",
    eventKind: "StartsUsing",
    match: { abilityId: ["7A4F", "7A50", "7A51"], source },
    updateState: ({ state, event }) => ({
      ...state,
      harvest: harvestByCast.get(event.abilityId) ?? null,
    }),
  },
  {
    id: "harvest-tethers",
    eventGroup: "harvestTethers",
    round: { startOn: ["forbidden-fruit", "harvest-start"] },
    condition: collectingTethers,
    events: {
      Tether: [
        {
          match: { id: tetherIds },
          preRun: ({ localState, event, world }) => {
            const targetId = world.actor(event.targetId).id;
            if (targetId === undefined || localState[`target:${targetId}`] === 1) {
              return localState;
            }
            return {
              ...localState,
              [`target:${targetId}`]: 1,
              targetCount: Number(localState.targetCount ?? 0) + 1,
            };
          },
        },
        {
          match: { id: tetherIds },
          condition: isYou,
          delayMs: 100,
          task: { oncePerRound: true, key: () => "personal" },
          postRun: ({ state, event }) => ({
            alerts: [callout(localTetherKey(event.id, state.harvest), { severity: "info" })],
          }),
        },
        {
          match: { id: tetherIds },
          condition: ({ state }) => state.harvest === null || state.harvest === "famine",
          delayMs: 100,
          task: { oncePerRound: true, key: () => "untethered" },
          postRun: (context) => finishTetherCollection(context, "warn"),
        },
        {
          match: { id: ["0006", "0039"] },
          delayMs: 200,
          task: { oncePerRound: true, key: () => "close" },
          postRun: (context) => finishTetherCollection(context, "close"),
        },
      ],
    },
  },
] satisfies NonNullable<EncounterDefinition<State, HarvestGroup>["triggers"]>;

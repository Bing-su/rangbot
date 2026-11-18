import {
  type EncounterTriggers,
  type RuleContext,
  beforeCastEnds,
  callout,
  isYou,
} from "$src/content/api";

import {
  pathGroup,
  priorityTowerSide,
  strategyEndingBait,
  strategyTower,
} from "./forsaken-strategy";
import { endKefkaPhase, kefka } from "./phase";
import { readDancingMadOptions } from "./settings";
import type { PathMarker, PathOfLight, State } from "./state";

const pathMarkers: Readonly<Partial<Record<string, PathMarker>>> = {
  "02CB": "stack",
  "02CC": "spread",
  "02CD": "cone",
};
const markerIds = ["02CB", "02CC", "02CD"] as const;
const towerImpacts = [13200, 23100, 34100, 44100, 55200, 65200, 76100, 86100];
const inP2 = ({ state }: { state: State }) => state.phase === "p2";

function roundAt(path: PathOfLight, nowMs: number): number | null {
  if (path.forsakenAtMs === null) {
    return null;
  }
  // An observed impact takes precedence. The margin avoids advancing during the same packet wave.
  const elapsed = nowMs - path.forsakenAtMs - 400;
  const estimated = towerImpacts.filter((impact) => impact <= elapsed).length + 1;
  return Math.max(path.nextRound, estimated);
}

function roundAtImpact(path: PathOfLight, nowMs: number): number | undefined {
  if (path.forsakenAtMs === null) {
    return undefined;
  }
  const elapsed = nowMs - path.forsakenAtMs;
  const index = towerImpacts.findIndex((time) => Math.abs(time - elapsed) < 2000);
  return index < 0 ? undefined : index + 1;
}

type World = RuleContext["world"];
type Strategy = ReturnType<typeof readDancingMadOptions>["forsaken"];

function localMarker(path: PathOfLight, world: World): PathMarker | "unmarked" {
  return path.marks[world.player.id ?? ""]?.marker ?? "unmarked";
}

function stackNames(path: PathOfLight, world: World): string[] {
  return Object.entries(path.marks)
    .filter(
      ([id, { marker, name }]) => marker === "stack" && name !== "" && !world.player.matches(id),
    )
    .map(([, { name }]) => name);
}

function rememberGroupMark(path: PathOfLight, target: string, round: number | null): PathOfLight {
  if (round === 1 && !path.firstMarks.includes(target)) {
    return { ...path, firstMarks: [...path.firstMarks, target] };
  }
  if (round === 2 && !path.secondMarks.includes(target)) {
    return { ...path, secondMarks: [...path.secondMarks, target] };
  }
  return path;
}

function thirdTowerStackSide(path: PathOfLight, world: World) {
  const group = pathGroup(path, world);
  const side = priorityTowerSide(path, world, group?.group === "B" ? group.members : [], "stack");
  if (side !== undefined) {
    return side === "left" ? "leftOuter" : "rightInner";
  }
  return undefined;
}

function firstTower(path: PathOfLight, world: World, strategy: Strategy) {
  const marker = localMarker(path, world);
  const preview = { severity: "info", durationMs: 9000 } as const;
  const role = world.player.role();
  if (marker === "stack") {
    if (strategy !== "none" && role !== undefined) {
      return callout("firstStrategyStack", {
        ...preview,
        values:
          role === "dps"
            ? { side: "right", position: "inner" }
            : { side: "left", position: "outer" },
      });
    }
    return callout("firstPathStack", preview);
  }
  const stacks = Object.entries(path.marks).filter(([, mark]) => mark.marker === "stack");
  const partners = stacks.flatMap(([id, mark]) => {
    const partnerRole = world.actor(id).role();
    return role !== undefined &&
      partnerRole !== undefined &&
      (role === "dps") === (partnerRole === "dps") &&
      mark.name !== ""
      ? [mark.name]
      : [];
  });
  const players = partners.length > 0 ? partners : stackNames(path, world);
  if (players.length === 0) {
    return callout("pathOddMarker", { ...preview, values: { round: 1, marker } });
  }
  return callout("firstPathPartners", {
    ...preview,
    values: { marker, players: players.join(", ") },
  });
}

function evenTower(path: PathOfLight, world: World, round: number, strategy: Strategy) {
  const assignment = strategyTower(path, world, round, strategy);
  if (assignment !== undefined) {
    return assignment;
  }
  const marker = localMarker(path, world);
  return callout(marker === "unmarked" ? "pathEvenBait" : "pathEvenMarker", {
    severity: "info",
    durationMs: 9000,
    values: marker === "unmarked" ? { round } : { round, marker },
  });
}

function oddTower(path: PathOfLight, world: World, round: number, strategy: Strategy) {
  const assignment = strategyTower(path, world, round, strategy);
  if (assignment !== undefined) {
    return assignment;
  }
  const marker = localMarker(path, world);
  if (marker === "stack") {
    const side = round === 3 && strategy === "none" ? thirdTowerStackSide(path, world) : undefined;
    if (side !== undefined) {
      return callout("pathThirdStackSide", { values: { side } });
    }
    const others = stackNames(path, world);
    return callout(others.length === 0 ? "pathOddStack" : "pathOddStacks", {
      values: others.length === 0 ? { round } : { round, players: others.join(", ") },
    });
  }
  return callout("pathOddMarker", { values: { round, marker } });
}

function endingBait(
  path: PathOfLight,
  world: World,
  round: number | null,
  future: boolean,
  strategy: Strategy,
) {
  const time = future ? "future" : "past";
  if (round === 9) {
    return callout(`pathFinal.${time}`);
  }
  if (round !== 3 && round !== 5 && round !== 7) {
    return callout("pathPrepareBait");
  }
  const assignment = strategyEndingBait(path, world, round, strategy, time);
  if (assignment !== undefined) {
    return assignment;
  }
  const marker = localMarker(path, world);
  if (marker === "stack") {
    const others = stackNames(path, world);
    return callout(others.length === 0 ? "pathBaitMarker" : "pathBaitStacks", {
      values: others.length === 0 ? { time, marker } : { time, players: others.join(", ") },
    });
  }
  return callout("pathBaitMarker", { values: { time, marker } });
}

export const pathTriggers: EncounterTriggers<State> = [
  {
    id: "path-clock",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: "BABC" },
    condition: ({ state }) => inP2({ state }) && state.path.forsakenAtMs === null,
    updateState: ({ state, nowMs }) => ({
      ...state,
      path: { ...state.path, forsakenAtMs: nowMs },
    }),
  },
  {
    id: "path-tower-impact",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: "BABE" },
    condition: inP2,
    suppressMs: 1000,
    updateState: ({ state, nowMs }) => {
      const round = roundAtImpact(state.path, nowMs);
      if (round === undefined || round < state.path.nextRound) {
        return state;
      }
      return { ...state, path: { ...state.path, nextRound: round + 1 } };
    },
  },
  {
    id: "path-marker-observed",
    eventKind: "headMarker",
    match: { markerId: markerIds },
    condition: inP2,
    updateState: ({ event, state, world, nowMs }) => {
      const target = world.actor(event.targetId).id;
      const marker = pathMarkers[event.markerId];
      if (target === undefined || marker === undefined) {
        return state;
      }
      const path = rememberGroupMark(state.path, target, roundAt(state.path, nowMs));
      return {
        ...state,
        path: {
          ...path,
          marks: {
            ...path.marks,
            [target]: { marker, name: event.target },
          },
        },
      };
    },
  },
  {
    id: "path-marker-cleared",
    eventKind: "LosesEffect",
    match: { effectId: "13DB" },
    condition: inP2,
    updateState: ({ event, state, world }) => {
      const target = world.actor(event.targetId).id;
      if (target === undefined || state.path.marks[target] === undefined) {
        return state;
      }
      const { [target]: _removed, ...marks } = state.path.marks;
      return { ...state, path: { ...state.path, marks } };
    },
  },
  {
    id: "path-tower-preview",
    eventKind: "headMarker",
    match: { markerId: markerIds },
    condition: (context) => {
      const round = roundAt(context.state.path, context.nowMs);
      if (round === null || round === 1) {
        return inP2(context) && isYou(context);
      }
      return inP2(context) && (round === 2 || round === 4 || round === 6);
    },
    delayMs: 100,
    suppressMs: 1000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, nowMs, context }) => {
      const round = roundAt(state.path, nowMs);
      if (round === null) {
        return {
          alerts: [
            callout("pathPersonalMarker", {
              severity: "info",
              durationMs: 9000,
              values: { marker: localMarker(state.path, world) },
            }),
          ],
        };
      }
      const { forsaken } = readDancingMadOptions(context.options);
      if (round === 1) {
        return { alerts: [firstTower(state.path, world, forsaken)] };
      }
      return round === 2 || round === 4 || round === 6
        ? { alerts: [evenTower(state.path, world, round, forsaken)] }
        : undefined;
    },
  },
  {
    id: "path-last-tower-preview",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: ["BABF", "BAC0", "BAC1", "BAC2"] },
    condition: ({ state, nowMs }) => inP2({ state }) && roundAt(state.path, nowMs) === 8,
    delayMs: 100,
    suppressMs: 10000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, context }) => ({
      alerts: [evenTower(state.path, world, 8, readDancingMadOptions(context.options).forsaken)],
    }),
  },
  {
    id: "path-ending-bait",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: ["BAD2", "BAD3"] },
    condition: inP2,
    delayMs: 1700,
    suppressMs: 1000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, world, event, nowMs, context }) => ({
      alerts: [
        endingBait(
          state.path,
          world,
          roundAt(state.path, nowMs),
          event.abilityId === "BAD2",
          readDancingMadOptions(context.options).forsaken,
        ),
      ],
    }),
  },
  {
    id: "path-bowtie-tank-limit-break",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: ["BAD2", "BAD3"] },
    condition: ({ state, world, nowMs, context }) =>
      inP2({ state }) &&
      world.player.isRole("tank") &&
      roundAt(state.path, nowMs) === 8 &&
      readDancingMadOptions(context.options).forsaken === "bowtie",
    delayMs: beforeCastEnds(3000),
    suppressMs: 1000,
    task: { cancelOn: endKefkaPhase },
    alert: callout("tankLimitBreak", { severity: "alarm" }),
  },
  {
    id: "path-ending-followup",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: ["BADC", "BADD"] },
    condition: inP2,
    suppressMs: 1000,
    postRun: ({ event, state, world, nowMs, context }) => {
      const round = roundAt(state.path, nowMs);
      if (round === 9 && event.abilityId === "BADC") {
        return { alerts: [callout("global.getBehind")] };
      }
      return round === 3 || round === 5 || round === 7
        ? {
            alerts: [
              oddTower(state.path, world, round, readDancingMadOptions(context.options).forsaken),
            ],
          }
        : undefined;
    },
  },
];

import {
  type EncounterTriggers,
  type RuleContext,
  callout,
  isYou,
  matchTable,
} from "$src/content/api";

import type { ActionId } from "./actions";
import type { Settings } from "./settings";
import { collectStatus, groupWarning, stackAssignments, stackSequence } from "./stacks";
import type { Color, State, Status, Tower } from "./state";

const boss = "Gorai the Uncaged";
const sparksEffects = { effectId: ["E17", "E18"] } as const;
const towerEffects = ["E0D", "E0E", "E0F", "E10", "E11", "E12", "E13", "E14"] as const;
const malformedEffects = ["E0D", "E0E", "E0F", "E11", "E12", "E13"] as const;
const limitCut = matchTable("markerId", [
  ["0150", 1],
  ["0151", 2],
  ["0152", 3],
  ["0153", 4],
]);
const towerByEffect = new Map<string, { color: Color; num: number }>([
  ["E0D", { color: "orange", num: 1 }],
  ["E0E", { color: "orange", num: 2 }],
  ["E0F", { color: "orange", num: 3 }],
  ["E10", { color: "orange", num: 4 }],
  ["E11", { color: "blue", num: 1 }],
  ["E12", { color: "blue", num: 2 }],
  ["E13", { color: "blue", num: 3 }],
  ["E14", { color: "blue", num: 4 }],
]);

function personalColor(world: RuleContext["world"], tower: Tower | undefined): Color | undefined {
  if (world.player.matches(tower?.blue?.targetId)) {
    return "blue";
  }
  return world.player.matches(tower?.orange?.targetId) ? "orange" : undefined;
}

function rousingTower(state: State, world: RuleContext["world"], durationMs: number, num: number) {
  if (num > 4) {
    return {};
  }
  const nextState = { ...state, towerStep: num };
  const color = personalColor(world, state.towers[num - 1]);
  if (color !== undefined) {
    return {
      state: nextState,
      alerts: [callout("coloredTower", { durationMs, values: { color, num } })],
    };
  }
  const next = personalColor(world, state.towers[num]);
  if (next !== undefined) {
    return {
      state: nextState,
      alerts: [
        callout("tetherThenTower", {
          durationMs,
          severity: "info",
          values: { color: next, num, next: num + 1 },
        }),
      ],
    };
  }
  return {
    state: nextState,
    alerts: [callout("tetherNumber", { durationMs, severity: "info", values: { num } })],
  };
}

function nextRousingTower(state: State, nowMs: number) {
  const counted = state.towerStep + 1;
  if (state.rousingCastEndsMs === null) {
    return counted;
  }
  // Burst starts 12 seconds after Malformed Prayer resolves, then repeats every 6 seconds.
  const timed = 2 + Math.round((nowMs - state.rousingCastEndsMs - 12000) / 6000);
  return Math.max(counted, timed);
}

function sortedTowers(status: readonly Status[]): Status[] {
  return [1, 2, 3].flatMap((number) =>
    status.filter((effect) => towerByEffect.get(effect.effectId)?.num === number),
  );
}

function assignmentsByPlayer(effects: readonly Status[]) {
  const assignments = new Map<string, Status[]>();
  for (const effect of effects) {
    const previous = assignments.get(effect.targetId) ?? [];
    previous.push(effect);
    assignments.set(effect.targetId, previous);
  }
  return [...assignments.values()];
}

function malformedSetup(state: State, world: RuleContext["world"]) {
  const assignments = assignmentsByPlayer(state.malformed);
  const mine = sortedTowers(
    assignments.find((effects) => world.player.matches(effects[0]?.targetId)) ?? [],
  );
  const colors = mine.map((effect) => towerByEffect.get(effect.effectId)?.color);
  const [first, second, third] = colors;
  if (mine.length !== 3 || first === undefined || second === undefined || third === undefined) {
    return { diagnostic: "insufficientEvidence" as const };
  }
  let partner: string | undefined;
  let mixed = 0;
  for (const effects of assignments) {
    const sorted = sortedTowers(effects);
    const earliest = sorted[0];
    const distinct = new Set(sorted.map((effect) => towerByEffect.get(effect.effectId)?.color));
    if (distinct.size === 2) {
      mixed += 1;
    }
    if (
      earliest !== undefined &&
      !world.player.matches(earliest.targetId) &&
      towerByEffect.get(earliest.effectId)?.color === first
    ) {
      partner ??= earliest.target;
    }
  }
  const mixture = mixed === assignments.length ? "full" : "half";
  return {
    state: { ...state, personalTowers: mine.map((effect) => effect.effectId) },
    alerts: [
      callout("malformedOrder", { durationMs: 10000, values: { first, second, third, mixture } }),
      {
        messageKey: "malformedPartner",
        severity: "info" as const,
        values: { color: first, player: partner ?? "???" },
      },
    ],
  };
}

function nextMalformedTower(state: State, durationMs: number) {
  const [effect, ...remaining] = state.personalTowers;
  const tower = effect === undefined ? undefined : towerByEffect.get(effect);
  if (tower === undefined) {
    return {};
  }
  return {
    state: { ...state, personalTowers: remaining },
    alerts: [
      callout("insideTower", { durationMs, values: { color: tower.color, num: tower.num } }),
    ],
  };
}

export function goraiRules(idFor: ActionId): EncounterTriggers<State, never, Settings> {
  return [
    {
      id: "sparks-round",
      eventKind: "StartsUsing",
      match: { abilityId: "8503", source: boss },
      updateState: ({ state }) => ({
        ...state,
        sparks: { round: state.sparks.round + 1, effects: [], second: null },
      }),
    },
    {
      id: "sparks-status",
      eventKind: "GainsEffect",
      match: sparksEffects,
      updateState: ({ state, event }) => ({
        ...state,
        sparks: { ...state.sparks, effects: collectStatus(state.sparks.effects, event) },
      }),
    },
    {
      id: "scurrying-sparks",
      eventKind: "GainsEffect",
      match: sparksEffects,
      delayMs: 500,
      suppressMs: 10000,
      postRun: ({ state, world, context }) => {
        const order = context.options.stackOrder;
        if (state.sparks.round !== 2) {
          const assignment = stackAssignments(state.sparks.effects, "E17", world, order);
          if (assignment === undefined) {
            return {};
          }
          return {
            alerts:
              assignment.stack === "stack"
                ? [assignment.info]
                : [groupWarning(assignment.stack), assignment.info],
          };
        }
        const groups = stackSequence(state.sparks.effects, "E17", "E18", world, order);
        if (groups === undefined) {
          return {};
        }
        return {
          state: { ...state, sparks: { ...state.sparks, second: groups.second } },
          alerts: [
            callout("groupSequence", { values: { first: groups.first, second: groups.second } }),
            groups.info,
          ],
        };
      },
    },
    {
      id: "sparks-followup",
      eventKind: "ActionEffect",
      match: { abilityId: [idFor("8505"), idFor("8506")] },
      suppressMs: 1000,
      postRun: ({ state }) => {
        const next = state.sparks.second;
        if (next === null) {
          return {};
        }
        return {
          state: { ...state, sparks: { ...state.sparks, second: null } },
          alerts: [groupWarning(next, "info")],
        };
      },
    },
    {
      id: "flintlock",
      eventKind: "StartsUsing",
      match: { abilityId: idFor("8525"), source: boss },
      delayMs: ({ event }) => event.castTimeMs,
      postRun: (input) => {
        if (isYou(input)) {
          return { alerts: [callout("stayBehindTank")] };
        }
        const { event, world } = input;
        const warning = world.player.isRole("tank")
          ? callout("blockLaser", { values: { player: event.target || "???" } })
          : callout("avoidLaser");
        return { alerts: [warning] };
      },
    },
    {
      id: "rousing-status",
      eventKind: "GainsEffect",
      match: { effectId: towerEffects },
      condition: ({ state }) => state.towerStep === 0,
      updateState: ({ state, event }) => {
        const tower = towerByEffect.get(event.effectId);
        if (tower === undefined) {
          return state;
        }
        const { target, targetId, effectId, durationMs } = event;
        const towers = state.towers.map((previous, index) =>
          index === tower.num - 1
            ? { ...previous, [tower.color]: { target, targetId, effectId, durationMs } }
            : previous,
        );
        return { ...state, towers };
      },
    },
    {
      id: "rousing-first-tower",
      eventKind: "StartsUsing",
      match: { abilityId: "8518", source: boss },
      condition: ({ state }) => state.towerStep === 0,
      postRun: ({ state, event, nowMs, world }) =>
        rousingTower({ ...state, rousingCastEndsMs: nowMs + event.castTimeMs }, world, 15000, 1),
    },
    {
      id: "reincarnation-towers",
      eventKind: "ActionExecution",
      match: { abilityId: idFor("851B"), source: boss },
      postRun: ({ state, nowMs, world }) => {
        if (state.personalTowers.length > 0) {
          const tower = towerByEffect.get(state.personalTowers[0] ?? "");
          return tower?.num === 1 ? {} : nextMalformedTower(state, 2000);
        }
        return state.towerStep === 0 || state.towerStep >= 4
          ? {}
          : rousingTower(state, world, 4000, nextRousingTower(state, nowMs));
      },
    },
    {
      id: "fighting-spirits-limit-cut",
      eventKind: "headMarker",
      match: { markerId: limitCut.keys },
      condition: isYou,
      postRun: ({ event }) => {
        const num = limitCut.get(event.markerId);
        return num === undefined
          ? {}
          : { alerts: [callout("number", { durationMs: 6000, values: { num } })] };
      },
    },
    {
      id: "malformed-status",
      eventKind: "GainsEffect",
      match: { effectId: malformedEffects },
      condition: ({ state }) => state.towerStep !== 0,
      updateState: ({ state, event }) => ({
        ...state,
        malformed: collectStatus(state.malformed, event),
      }),
    },
    {
      id: "malformed-reincarnation",
      eventKind: "GainsEffect",
      match: { effectId: malformedEffects },
      condition: ({ state }) => state.towerStep !== 0,
      delayMs: 500,
      suppressMs: 1000,
      postRun: ({ state, world }) => malformedSetup(state, world),
    },
    {
      id: "malformed-first-tower",
      eventKind: "LosesEffect",
      match: { effectId: ["E15", "E16"] },
      condition: isYou,
      postRun: ({ state }) => {
        const tower = towerByEffect.get(state.personalTowers[0] ?? "");
        return tower?.num === 1 ? nextMalformedTower(state, 4000) : {};
      },
    },
  ];
}

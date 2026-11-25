import {
  type EncounterTriggers,
  type RuleContext,
  beforeCastEnds,
  beforeEffectExpires,
  callout,
  isYou,
  responses,
} from "$src/content/api";

import { crossTell, endKefkaPhase, inP4, kefka, neoExdeath } from "./phase";
import type {
  CrossDuration,
  CrossPersonal,
  CrossSet,
  CrossTruth,
  GrandCross,
  State,
} from "./state";

type World = RuleContext["world"];
const effects = ["15A7", "15A8", "15A9", "15AA"] as const;
const woundEffects = ["1317", "15A5", "1318", "15A6", "566", "1558", "1C6"] as const;
const sets = ["first", "third"] as const;
const tells = [
  { set: "first", boss: "neo", atMs: 4900 },
  { set: "second", boss: "chaos", atMs: 10000 },
  { set: "third", boss: "neo", atMs: 19800 },
  { set: "fourth", boss: "chaos", atMs: 24900 },
] as const;
const waveTimes = [
  { set: "third", timing: "short", durationMs: 36000 },
  { set: "first", timing: "short", durationMs: 51000 },
  { set: "third", timing: "long", durationMs: 61000 },
  { set: "first", timing: "long", durationMs: 76000 },
] as const;

type PersonalEffect = { set: CrossSet; timing: CrossDuration; key: keyof CrossPersonal };
function shriekGroup(durationMs: number): CrossSet {
  return durationMs < 61000 ? "first" : "third";
}

function personalEffect(effectId: string, durationMs: number): PersonalEffect | undefined {
  if (effectId === "15A7") {
    return { set: shriekGroup(durationMs), timing: "short", key: "shriek" };
  }
  const keys = new Map<string, "fork" | "water" | "bomb">([
    ["15A8", "fork"],
    ["15A9", "water"],
    ["15AA", "bomb"],
  ]);
  const key = keys.get(effectId);
  const wave = waveTimes.find((entry) => Math.abs(durationMs - entry.durationMs) < 2000);
  return key === undefined || wave === undefined ? undefined : { ...wave, key };
}

function truthSlot(
  cross: GrandCross,
  boss: "neo" | "chaos",
  nowMs: number,
): CrossTruth | undefined {
  if (cross.openedAtMs === null) {
    return undefined;
  }
  const elapsed = nowMs - cross.openedAtMs;
  return tells.find((tell) => tell.boss === boss && Math.abs(tell.atMs - elapsed) < 2000)?.set;
}

function recoverNeoTruth(cross: GrandCross, set: CrossSet, nowMs: number) {
  const { recentNeo, truth } = cross;
  if (truth[set] !== undefined || recentNeo === null || cross.openedAtMs !== null) {
    return truth;
  }
  // A fresh Neo Exdeath tell leads the matching personal effects by about nine seconds.
  const age = nowMs - recentNeo.atMs;
  return age < 7000 || age > 11500 ? truth : { ...truth, [set]: recentNeo.real };
}

function recordPersonal(
  state: State,
  world: World,
  event: RuleContext<"GainsEffect", State>["event"],
  nowMs: number,
): State {
  const observed = personalEffect(event.effectId, event.durationMs);
  const target = world.actor(event.targetId).id;
  if (observed === undefined || target === undefined) {
    return state;
  }
  const cross = state.grandCross;
  const { set, key, timing } = observed;
  const truth = recoverNeoTruth(cross, set, nowMs);
  const shrieks =
    key === "shriek"
      ? { ...cross.shrieks, [set]: { ...cross.shrieks[set], [target]: event.target } }
      : cross.shrieks;
  const personal = world.player.matches(target)
    ? {
        ...cross.personal,
        [set]: { ...cross.personal[set], [key]: key === "shriek" ? true : timing },
      }
    : cross.personal;
  return { ...state, grandCross: { ...cross, truth, shrieks, personal } };
}

function movement(personal: CrossPersonal, real: boolean, timing: CrossDuration) {
  if (personal.fork === timing) {
    return real ? "spread" : "stack";
  }
  if (personal.water === timing) {
    return real ? "stack" : "spread";
  }
  return undefined;
}

function bombMovement(real: boolean) {
  return real ? "stop" : "move";
}

function earlyPersonal(cross: GrandCross, set: CrossSet) {
  const options = { severity: "info" } as const;
  const real = cross.truth[set];
  const personal = cross.personal[set];
  if (real === undefined) {
    return callout("global.aoe", options);
  }
  const gaze = real ? "away" : "face";
  const bomb = bombMovement(real);
  if (personal.shriek === true) {
    return callout("crossEarlyShriek", { ...options, values: { gaze, bomb, set } });
  }
  const timing = personal.fork ?? personal.water ?? personal.bomb;
  if (timing === undefined) {
    return callout("global.aoe", options);
  }
  const action = movement(personal, real, timing) ?? bomb;
  return callout("crossEarlyPersonal", { ...options, values: { action, timing } });
}

type Plan = { action: "stack" | "spread"; bomb?: "stop" | "move" };
export function crossPersonalPlan(cross: GrandCross, timing: CrossDuration): Plan | undefined {
  let plan: Plan | undefined;
  for (const set of sets) {
    const real = cross.truth[set];
    const personal = cross.personal[set];
    if (real === undefined) {
      if (personal.fork === timing || personal.water === timing || personal.bomb === timing) {
        return undefined;
      }
      continue;
    }
    if (Object.keys(personal).length === 0) {
      continue;
    }
    const action = movement(personal, real, timing);
    const bomb = personal.bomb === timing ? bombMovement(real) : plan?.bomb;
    const movementPlan = { action: action ?? plan?.action ?? "stack" };
    plan = bomb === undefined ? movementPlan : { ...movementPlan, bomb };
  }
  return plan;
}

function floodCall(cross: GrandCross, id: string) {
  const { wound, deathOrField } = cross;
  if (wound === null || deathOrField === null) {
    return undefined;
  }
  const real = id === "C392" || id === "C393";
  const blueLeft = id === "C3A2" || id === "C393";
  const keep = (deathOrField === "death") === real;
  const blue = (wound === "blue") === keep;
  const values = { color: blue ? "blue" : "purple", side: blue === blueLeft ? "left" : "right" };
  const plan = crossPersonalPlan(cross, "short");
  if (plan === undefined) {
    return callout("crossFlood", { values });
  }
  return plan.bomb === undefined
    ? callout("crossFloodPlan", { values: { ...values, action: plan.action } })
    : callout("crossFloodBomb", { values: { ...values, action: plan.action, bomb: plan.bomb } });
}

function shriekCall(cross: GrandCross, set: CrossSet, world: World, early: boolean) {
  const real = cross.truth[set];
  if (real === undefined) {
    return undefined;
  }
  const players = Object.entries(cross.shrieks[set]);
  const self = players.some(([id]) => world.player.matches(id));
  const listed = players
    .filter(([id, name]) => name !== "" && !world.player.matches(id))
    .map(([, name]) => name)
    .join(", ");
  const others = listed === "" ? "unknown" : "others";
  const includingYou = listed === "" ? "you" : "withYou";
  const targets = self ? includingYou : others;
  const values = { gaze: real ? "away" : "face", targets, players: listed };
  return early
    ? callout("crossShriekLater", { severity: "info", values })
    : callout("crossShriek", { durationMs: 3000, values });
}

export const grandCrossTriggers: EncounterTriggers<State> = [
  {
    id: "grand-cross-opening",
    eventKind: "ActionEffect",
    match: { source: kefka, abilityId: "C2DC" },
    condition: ({ state }) => inP4({ state }) && state.grandCross.openedAtMs === null,
    updateState: ({ state, nowMs }) => ({
      ...state,
      grandCross: { ...state.grandCross, openedAtMs: nowMs },
    }),
  },
  {
    id: "grand-cross-truth",
    eventKind: "GainsEffect",
    match: { effectId: "808" },
    condition: inP4,
    updateState: ({ state, event, nowMs }) => {
      const tell = crossTell(event.count);
      if (tell === undefined) {
        return state;
      }
      const { enemy, real } = tell;
      const observed = { atMs: nowMs, real };
      const cross = state.grandCross;
      const slot = truthSlot(cross, enemy, nowMs);
      return {
        ...state,
        grandCross: {
          ...cross,
          truth: slot === undefined ? cross.truth : { ...cross.truth, [slot]: real },
          [enemy === "neo" ? "recentNeo" : "recentChaos"]: observed,
        },
      };
    },
  },
  {
    id: "grand-cross-raidwide",
    eventKind: "StartsUsing",
    match: { abilityId: "BB14", source: neoExdeath },
    delayMs: beforeCastEnds(5000),
    task: { cancelOn: endKefkaPhase },
    response: responses.aoe(),
  },
  {
    id: "grand-cross-chaos-order",
    eventKind: "StartsUsing",
    match: { abilityId: ["BB20", "BB21"] },
    condition: inP4,
    delayMs: 1000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event, nowMs }) => {
      const truth = state.grandCross.recentChaos;
      if (truth === null || nowMs - truth.atMs > 2500) {
        return undefined;
      }
      const first = event.abilityId === "BB20";
      const element = truth.real === first ? "puddles" : "donuts";
      return {
        alerts: [
          callout("crossChaosOrder", {
            severity: "info",
            values: { element, timing: first ? "short" : "long" },
          }),
        ],
      };
    },
  },
  {
    id: "grand-cross-personal",
    eventKind: "GainsEffect",
    match: { effectId: effects },
    condition: inP4,
    updateState: ({ state, world, event, nowMs }) => recordPersonal(state, world, event, nowMs),
  },
  {
    id: "grand-cross-early-personal",
    eventKind: "GainsEffect",
    match: { effectId: effects },
    condition: (context) =>
      inP4(context) &&
      isYou(context) &&
      personalEffect(context.event.effectId, context.event.durationMs) !== undefined,
    instance: (event) => personalEffect(event.effectId, event.durationMs)?.set ?? "unknown",
    delayMs: 100,
    suppressMs: 2000,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event }) => {
      const detail = personalEffect(event.effectId, event.durationMs);
      return detail === undefined
        ? undefined
        : { alerts: [earlyPersonal(state.grandCross, detail.set)] };
    },
  },
  {
    id: "grand-cross-wound",
    eventKind: "GainsEffect",
    match: { effectId: woundEffects },
    condition: (context) => inP4(context) && isYou(context),
    updateState: ({ state, event }) => {
      const cross = state.grandCross;
      switch (event.effectId) {
        case "1317":
        case "15A5":
          return { ...state, grandCross: { ...cross, wound: "purple" } };
        case "1318":
        case "15A6":
          return { ...state, grandCross: { ...cross, wound: "blue" } };
        case "566":
        case "1558":
          return { ...state, grandCross: { ...cross, deathOrField: "death" } };
        default:
          return { ...state, grandCross: { ...cross, deathOrField: "field" } };
      }
    },
    delayMs: 100,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state }) => {
      const { wound, deathOrField, woundAnnounced } = state.grandCross;
      if (woundAnnounced || wound === null || deathOrField === null) {
        return undefined;
      }
      return {
        state: { ...state, grandCross: { ...state.grandCross, woundAnnounced: true } },
        alerts: [callout("crossWound", { severity: "info", values: { wound, deathOrField } })],
      };
    },
  },
  {
    id: "grand-cross-flood",
    eventKind: "StartsUsing",
    match: { source: neoExdeath, abilityId: ["C392", "C393", "C3A1", "C3A2"] },
    condition: inP4,
    postRun: ({ state, event }) => {
      const alert = floodCall(state.grandCross, event.abilityId);
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
  {
    id: "grand-cross-short",
    eventKind: "ActionEffect",
    match: { source: neoExdeath, abilityId: ["C394", "C395"] },
    condition: inP4,
    suppressMs: 100000,
    postRun: ({ state }) => {
      const plan = crossPersonalPlan(state.grandCross, "short");
      if (plan === undefined) {
        return undefined;
      }
      const alert =
        plan.bomb === undefined
          ? callout("crossPersonalAction", { values: { action: plan.action } })
          : callout("crossPersonalBomb", { values: { action: plan.action, bomb: plan.bomb } });
      return { alerts: [alert] };
    },
  },
  {
    id: "grand-cross-bomb-reminder",
    eventKind: "GainsEffect",
    match: { effectId: "15AA" },
    condition: (context) => inP4(context) && isYou(context),
    instance: (event) => String(event.durationMs),
    suppressMs: 1000,
    delayMs: beforeEffectExpires(3000),
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event }) => {
      const detail = personalEffect(event.effectId, event.durationMs);
      const truth = detail === undefined ? undefined : state.grandCross.truth[detail.set];
      return truth === undefined
        ? undefined
        : {
            alerts: [
              callout(truth ? "crossStopEverything" : "crossKeepMoving", { durationMs: 3000 }),
            ],
          };
    },
  },
  {
    id: "grand-cross-shriek-preview",
    eventKind: "GainsEffect",
    match: { effectId: "15A7" },
    condition: inP4,
    instance: (event) => shriekGroup(event.durationMs),
    suppressMs: 1000,
    delayMs: ({ event }) => (shriekGroup(event.durationMs) === "first" ? 51100 : 61100),
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event, world }) => {
      const alert = shriekCall(state.grandCross, shriekGroup(event.durationMs), world, true);
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
  {
    id: "grand-cross-shriek-reminder",
    eventKind: "GainsEffect",
    match: { effectId: "15A7" },
    condition: inP4,
    instance: (event) => shriekGroup(event.durationMs),
    suppressMs: 1000,
    delayMs: beforeEffectExpires(3000),
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event, world }) => {
      const alert = shriekCall(state.grandCross, shriekGroup(event.durationMs), world, false);
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
];

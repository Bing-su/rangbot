import { type EncounterTriggers, callout } from "$src/content/api";

import { crossPersonalPlan } from "./grand-cross";
import { iceAndThunder } from "./mystery-magic";
import { endKefkaPhase, inP4, kefka } from "./phase";
import { type GrandCross, type State, initialMagic } from "./state";

type Charge = "ice" | "thunder";

function chaosElement(
  cross: GrandCross,
  element: "entropy" | "fluid",
  durationMs: number,
  nowMs: number,
) {
  const early = element === "entropy" ? durationMs > 46000 : durationMs > 83000;
  const known = cross.truth[early ? "second" : "fourth"];
  if (known !== undefined || cross.openedAtMs !== null || cross.recentChaos === null) {
    return known;
  }
  const age = nowMs - cross.recentChaos.atMs;
  return age >= 7000 && age <= 13000 ? cross.recentChaos.real : undefined;
}

function lateAssignment(cross: GrandCross, raidwide: boolean) {
  const entropy = cross.elements.entropy;
  if (raidwide && entropy !== false) {
    return callout("global.bigAoe", { severity: "info", durationMs: 5000 });
  }
  const plan = crossPersonalPlan(cross, "long");
  if (plan === undefined) {
    return raidwide ? callout("global.bigAoe", { severity: "info", durationMs: 7000 }) : undefined;
  }
  if (raidwide) {
    return callout(plan.bomb === undefined ? "crossUpsurgePlan" : "crossUpsurgeBomb", {
      severity: "info",
      durationMs: 7000,
      values: plan,
    });
  }
  const severity = entropy === undefined ? "info" : "alert";
  return callout(plan.bomb === undefined ? "crossPersonalAction" : "crossPersonalBomb", {
    severity,
    durationMs: entropy === false ? 4400 : 9100,
    values: plan,
  });
}

function releasedElement(state: State, element: Charge): boolean | undefined {
  const { charged, releasedAfterMs } = state.grandCross.mana;
  const stored = charged[element];
  const displayed = state.magic.tells[element];
  const time = state.magic.tellTimes[element];
  if (
    stored === undefined ||
    displayed === undefined ||
    time === undefined ||
    time <= stored.observedAtMs ||
    (releasedAfterMs !== null && time < releasedAfterMs)
  ) {
    return undefined;
  }
  return displayed === stored.real;
}

function releasedTell(state: State) {
  const ice = releasedElement(state, "ice");
  const thunder = releasedElement(state, "thunder");
  if (ice !== undefined && thunder !== undefined) {
    return iceAndThunder(ice, thunder);
  }
  if (ice !== undefined) {
    return ice ? "crossAvoidIce" : "crossIntoIce";
  }
  if (thunder === undefined) {
    return undefined;
  }
  return thunder ? "crossAvoidThunder" : "crossIntoThunder";
}

function releaseCall(state: State) {
  const tell = releasedTell(state);
  const options = { severity: "info" } as const;
  if (state.grandCross.elements.fluid === true) {
    return tell === undefined
      ? callout("crossInDonut", options)
      : callout("crossReleaseDonut", { ...options, values: { tell } });
  }
  return tell === undefined ? undefined : callout(tell, options);
}

export const grandCrossElementTriggers: EncounterTriggers<State> = [
  {
    id: "grand-cross-chaos-elements",
    eventKind: "GainsEffect",
    match: { effectId: ["15AB", "15AC"] },
    condition: inP4,
    updateState: ({ state, event, nowMs }) => {
      const element = event.effectId === "15AB" ? "entropy" : "fluid";
      const cross = state.grandCross;
      const truth = chaosElement(cross, element, event.durationMs, nowMs);
      if (truth === undefined || cross.elements[element] === truth) {
        return state;
      }
      return {
        ...state,
        grandCross: { ...cross, elements: { ...cross.elements, [element]: truth } },
      };
    },
  },
  {
    id: "grand-cross-element-preparation",
    eventKind: "GainsEffect",
    match: { effectId: "15A7" },
    condition: inP4,
    instance: (event) => (event.durationMs < 61000 ? "short" : "long"),
    suppressMs: 1000,
    delayMs: ({ event }) => event.durationMs,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event }) => {
      const short = event.durationMs < 61000;
      const real = state.grandCross.elements[short ? "entropy" : "fluid"];
      if (real === undefined) {
        return undefined;
      }
      return {
        alerts: [
          callout(real === short ? "global.baitPuddles" : "crossStackDonuts", { durationMs: 6900 }),
        ],
      };
    },
  },
  {
    id: "grand-cross-ultima-upsurge",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "C24A" },
    condition: inP4,
    postRun: ({ state }) => {
      const alert = lateAssignment(state.grandCross, true);
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
  {
    id: "grand-cross-long-debuffs",
    eventKind: "GainsEffect",
    match: { effectId: "15AB" },
    condition: inP4,
    suppressMs: 100000,
    delayMs: ({ state, event }) =>
      event.durationMs + (state.grandCross.elements.entropy === false ? 4700 : 0),
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state }) => {
      const alert = lateAssignment(state.grandCross, false);
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
  {
    id: "grand-cross-fake-stray-spray",
    eventKind: "GainsEffect",
    match: { effectId: "15AC" },
    condition: inP4,
    suppressMs: 100000,
    delayMs: ({ event }) => event.durationMs,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state }) =>
      state.grandCross.elements.fluid === false
        ? { alerts: [callout("crossMoveAway")] }
        : undefined,
  },
  {
    id: "grand-cross-charge-opens",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BAA4" },
    condition: ({ state }) => inP4({ state }) && !state.grandCross.mana.started,
    updateState: ({ state }) => ({
      ...state,
      magic: initialMagic(),
      grandCross: { ...state.grandCross, mana: { ...state.grandCross.mana, started: true } },
    }),
  },
  {
    id: "grand-cross-mana-charge",
    eventKind: "GainsEffect",
    match: { effectId: ["5CC", "5CD"] },
    condition: inP4,
    updateState: ({ state }) =>
      state.grandCross.mana.started
        ? state
        : {
            ...state,
            grandCross: { ...state.grandCross, mana: { ...state.grandCross.mana, started: true } },
          },
    delayMs: 100,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state, event }) => {
      const element = event.effectId === "5CC" ? "ice" : "thunder";
      const real = state.magic.tells[element];
      const observedAtMs = state.magic.tellTimes[element];
      const { mana } = state.grandCross;
      if (real === undefined || observedAtMs === undefined || mana.charged[element] !== undefined) {
        return undefined;
      }
      return {
        state: {
          ...state,
          grandCross: {
            ...state.grandCross,
            mana: { ...mana, charged: { ...mana.charged, [element]: { real, observedAtMs } } },
          },
        },
      };
    },
  },
  {
    id: "grand-cross-charged-cast",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: ["C5DE", "BA95"] },
    condition: ({ state, event }) =>
      inP4({ state }) && (event.abilityId === "C5DE" || state.grandCross.mana.started),
    postRun: ({ state, event }) => {
      const isIce = event.abilityId === "BA95";
      const tell = state.magic.tells[isIce ? "ice" : "thunder"];
      if (tell === undefined) {
        return undefined;
      }
      const inward = isIce ? "crossIntoIce" : "crossIntoThunder";
      return { alerts: [callout(tell ? "crossAvoidTell" : inward, { severity: "info" })] };
    },
  },
  {
    id: "grand-cross-release-preparation",
    eventKind: "LosesEffect",
    match: { effectId: "5CA", target: kefka },
    condition: inP4,
    updateState: ({ state, nowMs }) => ({
      ...state,
      grandCross: {
        ...state.grandCross,
        mana: {
          ...state.grandCross.mana,
          releasedAfterMs: nowMs,
        },
      },
    }),
  },
  {
    id: "grand-cross-mana-release",
    eventKind: "StartsUsing",
    match: { source: kefka, abilityId: "BAA5" },
    condition: inP4,
    delayMs: ({ event }) => event.castTimeMs + 300,
    task: { cancelOn: endKefkaPhase },
    postRun: ({ state }) => {
      const alert = releaseCall(state);
      return alert === undefined ? undefined : { alerts: [alert] };
    },
  },
];

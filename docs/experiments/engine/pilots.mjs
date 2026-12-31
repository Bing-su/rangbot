import * as blasts from "#src/content/encounters/07-dt/raids/r4n/R4nBlasts.res.js";
import * as idyllic from "#src/content/encounters/07-dt/raids/r12s/R12sIdyllic.res.js";
import { initialIdyllic } from "#src/content/encounters/07-dt/raids/r12s/R12sIdyllicModel.res.js";

import { compile } from "./kernel.mjs";

// Adapt existing callbacks only for the observed input families in the pilots.
function matches(fields) {
  return (event) =>
    Object.entries(fields).every(([field, wanted]) =>
      Array.isArray(wanted) ? wanted.includes(event[field]) : wanted === event[field],
    );
}

const triple = compile([
  {
    id: "blasts",
    initial: blasts.empty,
    rules: [
      {
        kind: "StartsUsing",
        matches: matches({ abilityId: blasts.plans.keys }),
        run: ({ event }) => ({ value: blasts.startBlasts({ event }) }),
      },
      {
        kind: "GainsEffect",
        matches: matches({ effectId: "B9A", count: blasts.directions.keys }),
        run: ({ event, local }) => {
          const result = blasts.collectBlasts({ event, localState: local });
          if (result.localState !== undefined) {
            return { value: result.localState, alerts: result.alerts };
          }
        },
      },
    ],
  },
]);

const stakes = compile([
  {
    id: "count",
    initial: () => 0,
    rules: [
      {
        kind: "StartsUsing",
        matches: matches({ abilityId: "9C03" }),
        run: ({ local }) => ({
          value: local + 1,
          after: 20000,
          alerts: [{ messageKey: "stackNumber", severity: "info", values: { num: local + 1 } }],
        }),
        deliver: () => ({ value: 0 }),
      },
    ],
  },
]);

const actor = (id) => ({ id, matches: (other) => id === other });
function context({ local, event, player, position }) {
  const actorPosition = (id) => {
    const point = position(id);
    return point ? { kind: "available", observation: { event: point } } : { kind: "missing" };
  };
  return {
    event,
    world: { player: actor(player), actor, actorPosition },
    state: { phase: "idyllic", idyllic: local },
    localState: { announced: local.announced },
    context: { options: {} },
  };
}

function adapt(rule) {
  return {
    kind: rule.eventKind,
    matches: matches(rule.match),
    run(input) {
      const receipt = context(input);
      const state = rule.updateState(receipt);
      const value = { ...state.idyllic, announced: input.local.announced };
      if (rule.delayMs !== undefined) {
        return { value, after: rule.delayMs };
      }
      const result = rule.postRun({ ...receipt, state });
      return { value: { ...value, ...result?.localState }, alerts: result?.alerts };
    },
    deliver: (input) => rule.postRun(context(input)),
  };
}
const clones = compile([
  {
    id: "assignment",
    initial: () => ({ ...initialIdyllic(), announced: 0 }),
    relation: "plan",
    rules: [
      adapt(idyllic.idyllicSpawnOrder_rule),
      adapt(idyllic.idyllicCloneTethers_rule),
      adapt(idyllic.idyllicAbilityTethers_rule),
      adapt(idyllic.idyllicLockedTethers_rule),
    ],
  },
]);

export const plans = { triple, stakes, "leave-and-return": stakes, idyllic: clones };

// The opening raidwide belongs to a different rule. Compare only these mechanics.
function alertFacts({ messageKey, severity = "alert", values, dueMs }) {
  return { messageKey, severity, values, dueMs };
}
export function expected(frame) {
  return {
    count: frame.shared?.stakeCount,
    plan: frame.shared?.idyllic?.plan ?? null,
    deadlines: frame.deadlines,
    alerts: frame.alerts.filter((a) => a.messageKey !== "global.bigAoe").map(alertFacts),
  };
}
export function observed(run) {
  return {
    count: run.read("count"),
    plan: run.read("assignment")?.plan ?? null,
    deadlines: run.tasks().map((t) => t.dueMs),
    alerts: run.outputs().map(alertFacts),
  };
}

import {
  type Direction8,
  type EncounterTrigger,
  type EncounterTriggers,
  type RuleContext,
  callout,
} from "$src/content/api";
import { replicaPoint, replicaRequest } from "$src/content/encounters/07-dt/raids/replica-position";
import type { PositionOutcome } from "$src/engine/input/position-query";

import { cleaveSafeDirection, collapseCleaves, sequenceAlert } from "./mechanics";
import type { Cleave, State } from "./state";

const cleaveKey = (cleaves: readonly Cleave[]) =>
  JSON.stringify(cleaves.map(({ id, generation }) => [id, generation]));

const sparkProgressKnown = ({
  state,
  world,
}: Pick<RuleContext<"StartsUsing", State>, "state" | "world">) =>
  state.sparkCount >= 2 || state.sparkOpeningKnown || world.combatStart() !== undefined;

function directionsFor(
  cleaves: readonly Cleave[],
  world: RuleContext["world"],
  query?: PositionOutcome,
): Direction8[] | undefined {
  const directions: Direction8[] = [];
  for (const cleave of cleaves) {
    const heading = replicaPoint(cleave, world, query, "heading")?.heading;
    if (heading === undefined) {
      return undefined;
    }
    directions.push(cleaveSafeDirection(heading, cleave.side));
  }
  return directions;
}

function sparkCleaves({
  state,
  event,
  world,
}: Pick<RuleContext<"StartsUsing", State>, "state" | "event" | "world">): readonly Cleave[] {
  if (state.cleaves.length === 0) {
    return [];
  }
  const side = event.abilityId === "92BC" || event.abilityId === "92BE" ? "right" : "left";
  const collected: Cleave[] = [
    ...state.cleaves,
    { id: event.sourceId, side, generation: world.actor(event.sourceId).generation ?? null },
  ];
  return collected.length === 5 ? collected.slice(-3) : collected;
}

export const cleaves = [
  {
    id: "spark-counter",
    eventKind: "StartsUsing",
    match: { abilityId: ["92BC", "92BD", "92BE", "92BF"], source: "Wicked Thunder" },
    delayMs: 1000,
    postRun: ({ state }) => ({ state: { ...state, sparkCount: state.sparkCount + 1 } }),
  },
  {
    id: "spark-counter-recovery",
    eventKind: "ActionEffect",
    match: {
      abilityId: ["92AD", "92B0", "9B4F", "9B55", "9B56", "9B57", "92AA"],
      source: "Wicked Thunder",
    },
    updateState: ({ state, event }) => {
      // Fivefold and the post-flight transition follow the second boss cleave.
      const minimum = ["9B56", "9B57", "92AA"].includes(event.abilityId) ? 2 : 1;
      return {
        ...state,
        sparkCount: Math.max(minimum, state.sparkCount),
        sparkOpeningKnown: true,
        cleaves: minimum > state.sparkCount ? [] : state.cleaves,
      };
    },
  },
  {
    id: "clone-collect",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D6", "11D8"] },
    updateState: ({ event, state, world }) => {
      const actorId = world.actor(event.id).id;
      if (actorId === undefined) {
        return state;
      }
      const side = event.param1 === "11D8" ? ("left" as const) : ("right" as const);
      const entry = { id: actorId, side, generation: world.actor(actorId).generation ?? null };
      const existing = state.cleaves.some((cleave) => cleave.id === actorId);
      const collected = existing
        ? state.cleaves.map((cleave) => (cleave.id === actorId ? entry : cleave))
        : [...state.cleaves, entry];
      return { ...state, cleaves: collected };
    },
  },
  {
    id: "clone-preview-unknown",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D6", "11D8"] },
    condition: (context) => !sparkProgressKnown(context) && context.state.cleaves.length === 1,
    delayMs: 500,
    suppressMs: 1000,
    guard: ({ event, state, world }) =>
      state.cleaves.some((cleave) => world.actor(event.id).matches(cleave.id)),
    task: { cancelOn: { triggerId: "sidewise-spark" } },
    alert: callout("cloneSequenceUnknown", { severity: "info", durationMs: 7300 }),
  },
  {
    id: "clone-preview",
    eventKind: "ActorControlExtra",
    match: { category: "0197", param1: ["11D6", "11D8"] },
    condition: (context) =>
      sparkProgressKnown(context) &&
      (context.state.sparkCount < 2 || context.state.cleaves.length === 2),
    capture: ({ state, nowMs }) => ({
      cleaves: cleaveKey(state.cleaves),
      count: state.cleaves.length,
      opening: state.sparkCount < 2,
      dueAtMs: nowMs + 500,
    }),
    delayMs: 500,
    suppressMs: 1000,
    guard: ({ state, capture }) =>
      cleaveKey(state.cleaves.slice(0, capture.count)) === capture.cleaves,
    request: ({ state, world, capture }) =>
      replicaRequest(state.cleaves.slice(0, capture.count), world, "heading"),
    task: {
      key: () => "preview",
      cancelOn: { triggerId: "sidewise-spark" },
    },
    postRun: ({ state, world, capture, query }) => {
      const collected = state.cleaves.slice(0, capture.count);
      // A reply belongs to the collected prefix; later clone observations remain available to the combo.
      const next = capture.opening
        ? { ...state, cleaves: state.cleaves.slice(capture.count) }
        : state;
      const directions = directionsFor(collected, world, query);
      if (directions === undefined || directions.length === 0) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const collapsed = collapseCleaves(directions);
      const first = collapsed[0];
      const expiresAtMs = capture.dueAtMs + 7300;
      const alert =
        collapsed.length === 1 && collected.length === 2 && first !== undefined
          ? callout("twice", { severity: "info", expiresAtMs, values: { dir: first } })
          : sequenceAlert(collapsed, { expiresAtMs });
      return { state: next, alerts: [alert] };
    },
  } satisfies EncounterTrigger<
    State,
    { cleaves: string; count: number; opening: boolean; dueAtMs: number }
  >,
  {
    id: "sidewise-spark",
    eventKind: "StartsUsing",
    match: { abilityId: ["92BC", "92BD", "92BE", "92BF"], source: "Wicked Thunder" },
    capture: ({ state, event, world, nowMs }) => ({
      cleaves: cleaveKey(state.cleaves),
      bossGeneration: world.actor(event.sourceId).generation ?? -1,
      sequenceKnown:
        sparkProgressKnown({ state, world }) &&
        (state.sparkCount < 2 || state.cleaves.length === 4),
      dueAtMs: nowMs,
    }),
    guard: ({ state, capture }) => cleaveKey(state.cleaves) === capture.cleaves,
    request: (context) =>
      context.capture.sequenceKnown
        ? replicaRequest(sparkCleaves(context), context.world, "heading")
        : undefined,
    postRun: ({ event, state, world, capture, query }) => {
      if ((world.actor(event.sourceId).generation ?? -1) !== capture.bossGeneration) {
        return {};
      }
      const side = event.abilityId === "92BC" || event.abilityId === "92BE" ? "right" : "left";
      const expiresAtMs = capture.dueAtMs + 7300;
      const next = { ...state, cleaves: [] };
      if (!capture.sequenceKnown) {
        return {
          state: next,
          alerts: [callout("cloneSequenceUnknown", { severity: "info", expiresAtMs })],
        };
      }
      if (state.cleaves.length === 0) {
        return {
          state: next,
          alerts: [
            callout(side === "right" ? "global.goLeft" : "global.goRight", {
              severity: "info",
              expiresAtMs,
            }),
          ],
        };
      }
      const directions = directionsFor(sparkCleaves({ state, event, world }), world, query);
      if (directions === undefined) {
        return { state: next, diagnostic: "insufficientEvidence" };
      }
      const collapsed = collapseCleaves(directions);
      const first = collapsed[0];
      return {
        state: next,
        alerts: [
          collapsed.length === 1 && first !== undefined
            ? callout("stay", { severity: "info", expiresAtMs, values: { dir: first } })
            : sequenceAlert(collapsed, { expiresAtMs }),
        ],
      };
    },
  } satisfies EncounterTrigger<
    State,
    { cleaves: string; bossGeneration: number; sequenceKnown: boolean; dueAtMs: number }
  >,
] satisfies EncounterTriggers<State>;

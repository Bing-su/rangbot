import {
  type EncounterDefinition,
  type RuleContext,
  callout,
  castsFrom,
  defineEncounter,
  matchTable,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";
import { sameActor } from "$src/engine/actor-id";

const source = "Sphatika";
const cast = castsFrom(source, { condition: inCombat });
type Direction = "front" | "back" | "left" | "right";
type Order = readonly [Direction, Direction, Direction, Direction];
type State = { bearing: { caster: string; order: Order } | null; remaining: Direction[] };
const initialState = (): State => ({ bearing: null, remaining: [] });

const stances = ["6BE8", "6BE9"] as const;
const followUps = [
  "6BEA",
  "6BEB",
  "6BEC",
  "6BED",
  "6BEE",
  "6BEF",
  "6BF0",
  "6BF1",
  "6C42",
  "6C43",
] as const;

const bearings = matchTable<Order>("abilityId", [
  ["6BE4", ["back", "front", "front", "back"]],
  ["6BE5", ["back", "front", "right", "left"]],
  ["6BE6", ["front", "back", "left", "right"]],
  ["6BE7", ["right", "left", "left", "right"]],
]);
const opposite = {
  front: "back",
  back: "front",
  left: "right",
  right: "left",
} satisfies Record<Direction, Direction>;

function startStance(context: RuleContext<"StartsUsing", State>) {
  const { event, state } = context;
  if (state.bearing === null) {
    return { state: initialState() };
  }
  const [first, second, third, fourth] = state.bearing.order;
  const order: Order =
    event.abilityId === "6BE9"
      ? [opposite[first], opposite[second], opposite[third], opposite[fourth]]
      : [first, second, third, fourth];
  const [opening, next, later, last] = order;
  return {
    state: { bearing: null, remaining: [next, later, last] },
    alerts: inCombat(context)
      ? [
          callout("stanceSequence", {
            severity: "info",
            durationMs: 10000,
            speechKey: undefined,
            values: { first: opening, second: next, third: later, fourth: last },
          }),
          callout(`direction.${opening}`),
        ]
      : [],
  };
}

function warnStep(context: RuleContext<"StartsUsing", State>) {
  const { state } = context;
  const [next, ...remaining] = state.remaining;
  if (next === undefined) {
    // A follow-up proves the stance already started, even when its cast was not seen.
    return state.bearing === null ? {} : { state: initialState() };
  }
  return {
    state: { ...state, remaining },
    alerts: inCombat(context) ? [callout(`direction.${next}`)] : [],
  };
}

export const encounter = defineEncounter({
  id: "ew-hunt-sphatika",
  zoneId: "3BD",
  rootActor: (event) => (event.kind === "StartsUsing" ? event.sourceId : undefined),
  initialState,
  triggers: [
    cast("gnaw", "6BE1", responses.tankBuster()),
    cast("caterwaul", "6BE3", responses.aoe()),
    {
      id: "brace",
      eventKind: "StartsUsing",
      match: { abilityId: bearings.keys, source },
      updateState: ({ event }) => {
        const order = bearings.get(event.abilityId);
        return {
          bearing: order === undefined ? null : { caster: event.sourceId, order },
          remaining: [],
        };
      },
    },
    {
      id: "stance",
      eventKind: "StartsUsing",
      match: { abilityId: stances, source },
      postRun: startStance,
    },
    {
      id: "stance-step",
      eventKind: "StartsUsing",
      match: { abilityId: followUps, source },
      postRun: warnStep,
    },
    {
      id: "discard-spent-brace",
      eventKind: "ActionEffect",
      match: { abilityId: [...stances, ...followUps], source },
      // A surviving impact proves a pending Brace was spent. Casts own the step progression.
      condition: ({ state, event }) => sameActor(state.bearing?.caster, event.sourceId),
      updateState: ({ state }) => ({ ...state, bearing: null }),
    },
  ],
} satisfies EncounterDefinition<State>);

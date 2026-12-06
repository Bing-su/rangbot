import {
  type EncounterDefinition,
  type RuleContext,
  actionExecutionKey,
  callout,
  defineEncounter,
  matchTable,
  onCast,
  responses,
} from "$src/content/api";
import { inCombat } from "$src/content/encounters/06-ew/hunts/observed-combat";

const source = "Ruminator";
const hits = {
  advance: { out: "6900", in: "6901" },
  reversal: { out: "6637", in: "6638" },
};
const directionKey = { in: "global.getIn", out: "global.getOut" };
const indicatorCount = 4;

type Direction = keyof typeof directionKey;
type Resolution = { kind: "advance"; opening: Direction } | { kind: "reversal" };
type Impact = { abilityId: string; direction: Direction };
type State = {
  trace: { opening: Direction; directions: readonly Direction[] | null } | null;
  remainingImpacts: readonly Impact[];
  uncertainImpact: boolean;
  received: Readonly<Record<string, true>>;
};

const resolutions = matchTable<Resolution>("abilityId", [
  ["68FE", { kind: "advance", opening: "out" }],
  ["68FF", { kind: "advance", opening: "in" }],
  ["6923", { kind: "reversal" }],
  ["6924", { kind: "reversal" }],
]);

const initialState = (): State => ({
  trace: null,
  remainingImpacts: [],
  uncertainImpact: false,
  received: {},
});

function collectIndicator({ event, state }: RuleContext<"StartsUsing", State>): State {
  const { trace } = state;
  if (trace === null || trace.directions === null) {
    return state;
  }
  const direction = event.abilityId === "68FC" ? "out" : "in";
  const ordered =
    trace.directions.length < indicatorCount &&
    (trace.directions.length > 0 || direction === trace.opening);
  return {
    ...state,
    trace: { ...trace, directions: ordered ? [...trace.directions, direction] : null },
  };
}

function resolveImpacts(
  trace: State["trace"],
  abilityId: string,
  resolution: Resolution | undefined,
) {
  const [one, two, three, four] = trace?.directions ?? [];
  // The Advance IDs corroborate Trace's opening. The source conflicts on the Reversal IDs.
  if (
    resolution === undefined ||
    one === undefined ||
    two === undefined ||
    three === undefined ||
    four === undefined ||
    (resolution.kind === "advance" && one !== resolution.opening)
  ) {
    return null;
  }
  const { kind } = resolution;
  const [first, second, third, fourth] =
    kind === "reversal" ? [four, three, two, one] : [one, two, three, four];
  return [
    { abilityId, direction: first },
    { abilityId: hits[kind][second], direction: second },
    { abilityId: hits[kind][third], direction: third },
    { abilityId: hits[kind][fourth], direction: fourth },
  ] as const;
}

function startSequence(context: RuleContext<"StartsUsing", State>) {
  const { event, state } = context;
  const resolution = resolutions.get(event.abilityId);
  const impacts = resolveImpacts(state.trace, event.abilityId, resolution);
  const announce = inCombat(context);
  if (impacts === null) {
    const opening = state.trace?.opening;
    const confirmed = resolution?.kind === "advance" && opening === resolution.opening;
    return {
      state: { ...state, trace: null, remainingImpacts: [], uncertainImpact: false },
      alerts: announce ? [callout(confirmed ? directionKey[opening] : "global.dirUnknown")] : [],
      diagnostic: "insufficientEvidence",
    };
  }
  const [{ direction: first }, { direction: second }, { direction: third }, { direction: fourth }] =
    impacts;
  return {
    state: { ...state, trace: null, remainingImpacts: impacts, uncertainImpact: false },
    alerts: announce
      ? [
          callout("sequence", {
            speechKey: undefined,
            severity: "info",
            durationMs: 5000,
            values: { first, second, third, fourth },
          }),
          callout(directionKey[first]),
        ]
      : [],
  };
}

function advanceSequence(context: RuleContext<"ActionEffect", State>) {
  const { event, state } = context;
  const execution = actionExecutionKey(event);
  if (Object.hasOwn(state.received, execution)) {
    return {};
  }
  // An idle impact can also be replayed during the next Trace.
  const observed: State = {
    ...state,
    trace: null,
    received: { ...state.received, [execution]: true },
  };
  // A resolution effect can establish the opening impact when its cast was not seen.
  const impacts =
    resolveImpacts(state.trace, event.abilityId, resolutions.get(event.abilityId)) ??
    state.remainingImpacts;
  const index = impacts.findIndex(({ abilityId }) => abilityId === event.abilityId);
  if (index < 0) {
    return { state: { ...observed, remainingImpacts: [], uncertainImpact: false } };
  }
  const remaining = impacts.slice(index + 1);
  // Once a gap is known, keep all possible later impacts until an observed ID fixes the position.
  const uncertainImpact =
    (index > 0 || state.uncertainImpact) &&
    remaining.some(({ abilityId }) => abilityId === event.abilityId);
  const next = remaining[0]?.direction;
  return {
    state: { ...observed, remainingImpacts: remaining, uncertainImpact },
    alerts:
      !uncertainImpact && next !== undefined && inCombat(context)
        ? [callout(directionKey[next], { severity: "info" })]
        : [],
  };
}

export const encounter = defineEncounter({
  id: "ew-hunt-ruminator",
  zoneId: "3BF",
  initialState,
  rootActor: (event) => {
    if (
      event.kind === "StartsUsing" ||
      event.kind === "Ability" ||
      event.kind === "NetworkAOEAbility"
    ) {
      return event.sourceId;
    }
    return undefined;
  },
  triggers: [
    {
      id: "chitinous-trace",
      eventKind: "StartsUsing",
      match: { abilityId: ["68FA", "68FB"], source },
      updateState: ({ event, state }) => ({
        ...state,
        remainingImpacts: [],
        uncertainImpact: false,
        trace: { opening: event.abilityId === "68FA" ? "out" : "in", directions: [] },
      }),
    },
    {
      id: "chitinous-indicator",
      eventKind: "StartsUsing",
      match: { abilityId: ["68FC", "68FD"], source },
      updateState: collectIndicator,
    },
    {
      id: "chitinous-advance-or-reversal",
      eventKind: "StartsUsing",
      match: { abilityId: resolutions.keys, source },
      postRun: startSequence,
    },
    {
      id: "chitinous-impact",
      eventKind: "ActionEffect",
      match: {
        abilityId: [
          ...resolutions.keys,
          ...Object.values(hits.advance),
          ...Object.values(hits.reversal),
        ] as const,
        source,
      },
      postRun: advanceSequence,
    },
    onCast("stygian-vapor", { abilityId: "6902", source }, responses.aoe(), {
      condition: inCombat,
    }),
  ],
} satisfies EncounterDefinition<State>);

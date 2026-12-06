import {
  type ActorReference,
  type EncounterTrigger,
  type EncounterTriggers,
  bearingRadians,
  callout,
  direction4,
  isYou,
  onCast,
  positionEvidence,
  responses,
  rotate8,
} from "$src/content/api";

import {
  type State,
  adelphel,
  center,
  chainByMarker,
  grinnaux,
  markerId,
  markers,
  thordan,
  timing,
} from "./state";

const adelphelJump = {
  id: "adelphel-knockback-direction",
  eventKind: "NameToggle",
  match: { toggle: "01" },
  condition: ({ state, event, world }) =>
    state.phase === "door" &&
    !state.adelphelJumped &&
    world.actor(event.id).matchesReference(state.adelphel),
  updateState: ({ state }) => ({ ...state, adelphelJumped: true }),
  capture: ({ state, nowMs }) => ({ actor: state.adelphel, sampleFromMs: nowMs + 100 }),
  delayMs: 100,
  request: ({ capture }) =>
    capture.actor === null
      ? undefined
      : {
          actorIds: [capture.actor.id],
          notBeforeMs: capture.sampleFromMs,
          ...timing,
        },
  guard: ({ state }) => state.phase === "door",
  postRun: ({ capture, world, query }) => {
    const position = positionEvidence(
      world,
      capture.actor,
      { ...timing, notBeforeMs: capture.sampleFromMs },
      query,
    );
    const bearing = position === undefined ? undefined : bearingRadians(center, position);
    const dir = bearing === undefined ? "unknown" : rotate8(direction4(bearing), 4);
    return {
      alerts: [callout("adelphel.adelphelLocation", { severity: "info", values: { dir } })],
    };
  },
} satisfies EncounterTrigger<State, { actor: ActorReference | null; sampleFromMs: number }>;

export const openingTriggers: EncounterTriggers<State> = [
  onCast("holiest-of-holy", { abilityId: "62D4", source: adelphel }, responses.aoe()),
  onCast("holiest-hallowing", { abilityId: "62D0", source: adelphel }, responses.interrupt()),
  {
    id: "empty-dimension",
    eventKind: "StartsUsing",
    match: { abilityId: "62DA", source: grinnaux },
    postRun: ({ state }) => ({
      state: { ...state, emptyDimension: true },
      alerts: [
        callout(
          state.phase === "door" && !state.emptyDimension
            ? "dimensions.inAndTether"
            : "global.getIn",
        ),
      ],
    }),
  },
  onCast("full-dimension", { abilityId: "62DB", source: grinnaux }, callout("global.getOut")),
  {
    id: "faith-unmoving",
    eventKind: "StartsUsing",
    match: { abilityId: "62DC", source: grinnaux },
    condition: ({ state }) => state.phase !== "thordan-return",
    response: responses.knockback(),
  },
  {
    id: "door-markers",
    eventKind: "headMarker",
    condition: (context) => context.state.phase === "door" && isYou(context),
    postRun: (context) => {
      const marker = markerId(context);
      if (marker === markers.slash) {
        return { alerts: [callout("slash.slashOnYou")] };
      }
      const mark = marker === undefined ? undefined : chainByMarker.get(marker);
      return { alerts: mark === undefined ? [] : [callout(`shapes.${mark}`)] };
    },
  },
  {
    id: "adelphel-actor",
    eventKind: "ActionEffect",
    match: { abilityId: "62D2", source: adelphel },
    updateState: ({ state, event, world }) => ({
      ...state,
      adelphel: world.actor(event.sourceId).reference,
    }),
  },
  adelphelJump,
  {
    id: "brightwing-counter",
    eventKind: "ActionExecution",
    match: { abilityId: "6319" },
    suppressMs: 1000,
    postRun: ({ state }) => ({
      state: {
        ...state,
        brightwing: state.brightwing + 1,
      },
      alerts:
        state.brightwing <= 4
          ? [callout(`brightwing.dive${state.brightwing}`, { severity: "info" })]
          : [],
    }),
  },
  {
    id: "brightwing-move",
    eventKind: "ActionEffect",
    match: { abilityId: "6319", source: "Ser Charibert" },
    condition: isYou,
    suppressMs: 1000,
    response: responses.moveAway({ severity: "alert" }),
  },
  {
    id: "skyblind",
    eventKind: "GainsEffect",
    match: { effectId: "A65" },
    condition: isYou,
    delayMs: ({ event }) => event.durationMs,
    response: responses.moveAway(),
  },
  {
    id: "mercy-concealed",
    eventKind: "StartsUsing",
    match: { abilityId: "63C8", source: thordan },
    guard: ({ state }) => state.phase === "thordan",
    delayMs: ({ event }) => event.castTimeMs,
    response: responses.moveAway(),
  },
];

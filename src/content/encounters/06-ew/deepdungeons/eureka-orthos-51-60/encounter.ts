import {
  type EncounterDefinition,
  type RuleContext,
  actionExecutionKey,
  callout,
  cardinals,
  defineEncounter,
  direction4,
  headingBearingRadians,
  isYou,
  onCast,
  responses,
} from "$src/content/api";

const minotaur = "Servomechanical Minotaur 16";
const ymir = "Orthos Ymir";
const rockfin = "Orthos Rockfin";
const zaratan = "Orthos Zaratan";
const stingray = "Orthos Stingray";
const octuple = { abilityId: "7C80", source: minotaur } as const;
const swipeDurationMs = 18000;
const swipePatterns = [
  { messageKey: "swipeRepeat", offsets: [0, 2, 1, 3, 0, 2, 1, 3] },
  { messageKey: "swipeRewind", offsets: [0, 2, 1, 3, 3, 1, 2, 0] },
] as const;
const swipeCount = swipePatterns[0].offsets.length;
const firstDistinguishableSwipe = 5;

type State = {
  octuple: { casterId: string; endsMs: number; bearings: readonly number[] } | null;
  swipeWarning: { id: string; untilMs: number } | null;
  lastResolution: string | null;
};

const initialState = (): State => ({
  octuple: null,
  swipeWarning: null,
  lastResolution: null,
});

function warnSwipes(state: State, nowMs: number, messageKey: string) {
  const id = `octuple-swipe-warning:${nowMs}:${messageKey}`;
  const previous = state.swipeWarning?.id;
  return {
    state: {
      ...state,
      swipeWarning: { id, untilMs: nowMs + swipeDurationMs },
    },
    retract: previous === undefined || previous === id ? [] : [previous],
    alerts: [callout(messageKey, { id, durationMs: swipeDurationMs })],
  };
}

function collectSwipe({ event, nowMs, state }: RuleContext<"StartsUsingExtra", State>) {
  const active = state.octuple;
  if (active === null || nowMs > active.endsMs) {
    if (state.swipeWarning !== null && nowMs < state.swipeWarning.untilMs) {
      return {};
    }
    return warnSwipes({ ...state, octuple: null }, nowMs, "avoidSwipes");
  }
  if (active.bearings.length === swipeCount) {
    return {};
  }
  const bearing = headingBearingRadians(event.heading);
  const openingBearing = active.bearings[0] ?? bearing;
  const bearings = [...active.bearings, bearing];
  const nextState = { ...state, octuple: { ...active, bearings } };
  // Round relative to the opener so diagonal packet headings keep their quarter-turn offsets.
  const offsets = bearings.map((heading) =>
    cardinals.indexOf(direction4(heading - openingBearing)),
  );
  const pattern = swipePatterns.find(({ offsets: expected }) =>
    offsets.every((offset, index) => expected[index] === offset),
  );
  if (pattern === undefined) {
    return {
      ...warnSwipes({ ...state, octuple: null }, nowMs, "avoidSwipes"),
      diagnostic: "insufficientEvidence",
    };
  }
  // The packet has no swipe ordinal. A surviving final heading can look like a valid fifth.
  return bearings.length === firstDistinguishableSwipe
    ? warnSwipes(nextState, nowMs, pattern.messageKey)
    : { state: nextState };
}

export const encounter = defineEncounter({
  id: "ew-deep-dungeon-eureka-orthos-51-60",
  zoneId: "450",
  initialState,
  resetOn: [
    { combatTransition: "changed" },
    { eventKind: "ActorControl", match: { command: ["4000000F", "40000010"] } },
  ],
  triggers: [
    onCast(
      "hypothermal-combustion",
      { abilityId: "7EF0", source: "Orthos Ice Sprite" },
      callout("global.getOut"),
    ),
    onCast("gelid-charge", { abilityId: "819C", source: ymir }, responses.stun()),
    {
      id: "ice-spikes",
      eventKind: "GainsEffect",
      match: { effectId: "C6", target: ymir },
      alert: callout("stopAttackingTarget"),
      resolve: ({ event }) => ({ target: event.target }),
    },
    onCast("aqua-spear", { abilityId: "7EF4", source: rockfin }, responses.breakLineOfSight(), {
      condition: isYou,
    }),
    onCast(
      "crab-dribble",
      { abilityId: "7EE5", source: "Orthos Big Claw" },
      callout("global.goFront"),
    ),
    onCast(
      "sewer-water-back",
      { abilityId: "7EEB", source: zaratan },
      callout("backThenFront", {
        speechKey: "backThenFrontSpeech",
      }),
    ),
    onCast(
      "sewer-water-front",
      { abilityId: "7EEC", source: zaratan },
      callout("frontThenBack", {
        speechKey: "frontThenBackSpeech",
      }),
    ),
    onCast("expulsion", { abilityId: "81A1", source: stingray }, callout("global.getOut")),
    onCast("electric-whorl", { abilityId: "81A2", source: stingray }, callout("global.getUnder")),
    onCast(
      "bullish-swipe",
      { abilityId: "801B", source: minotaur },
      callout("global.awayFromFront"),
    ),
    onCast("bullish-swing", { abilityId: "7C83", source: minotaur }, callout("global.getOut")),
    onCast(
      "disorienting-groan",
      { abilityId: "7C84", source: minotaur },
      callout("global.getUnder"),
    ),
    {
      id: "octuple-swipe",
      eventKind: "StartsUsing",
      match: octuple,
      postRun: ({ event, nowMs, state }) => ({
        state: {
          ...state,
          octuple: { casterId: event.sourceId, endsMs: nowMs + event.castTimeMs, bearings: [] },
          swipeWarning: null,
        },
        retract: state.swipeWarning === null ? [] : [state.swipeWarning.id],
      }),
    },
    {
      id: "octuple-telegraph",
      eventKind: "StartsUsingExtra",
      match: { id: "7C7B" },
      postRun: collectSwipe,
    },
    {
      id: "octuple-swipe-cleanup",
      eventKind: "ActionEffect",
      match: octuple,
      postRun: ({ event, state, world }) => {
        const resolution = actionExecutionKey(event);
        if (resolution === state.lastResolution) {
          return {};
        }
        if (
          state.octuple !== null &&
          !world.actor(state.octuple.casterId).matches(event.sourceId)
        ) {
          return {};
        }
        return { state: { ...state, octuple: null, lastResolution: resolution } };
      },
    },
    onCast("thundercall", { abilityId: "7C81", source: minotaur }, responses.aoe()),
  ],
} satisfies EncounterDefinition<State>);

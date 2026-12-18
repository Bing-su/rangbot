open EncounterDefinition

type octuple = {casterId: string, endsMs: float, bearings: array<float>}
type swipeWarning = {id: string, untilMs: float}
type state = {
  octuple: Null.t<octuple>,
  swipeWarning: Null.t<swipeWarning>,
  lastResolution: Null.t<string>,
}
type cast = {sourceId: string, castTimeMs: float}
type telegraph = {heading: float}
type action = {sourceId: string, abilityId: string, actionSequence: string}
type swipePattern = {messageKey: string, offsets: array<int>}
type context<'event> = OrthosFloor.context<state, 'event>

@module("#src/engine/log/ActionExecutions.res.js")
external actionExecutionKey: action => string = "actionExecutionKey"

let minotaur = "Servomechanical Minotaur 16"
let cast = castFrom(minotaur)
let zaratan = castFrom("Orthos Zaratan")
let stingray = castFrom("Orthos Stingray")
let ymir = "Orthos Ymir"
let octuple = {abilityId: One("7C80"), source: minotaur}
let swipeDurationMs = 18000.0
let swipePatterns = [
  {messageKey: "swipeRepeat", offsets: [0, 2, 1, 3, 0, 2, 1, 3]},
  {messageKey: "swipeRewind", offsets: [0, 2, 1, 3, 3, 1, 2, 0]},
]
let swipeCount = 8
let firstDistinguishableSwipe = 5

let initialState = () => {octuple: Null.null, swipeWarning: Null.null, lastResolution: Null.null}

let warnSwipes = (state, nowMs, messageKey): decision<state> => {
  let id = "octuple-swipe-warning:" ++ Float.toString(nowMs) ++ ":" ++ messageKey
  let retract = switch state.swipeWarning->Null.toOption {
  | Some(previous) if previous.id != id => [previous.id]
  | _ => []
  }
  {
    state: {...state, swipeWarning: Null.make({id, untilMs: nowMs +. swipeDurationMs})},
    retract,
    alerts: [authoredAlert(messageKey, ~options={id, durationMs: swipeDurationMs})],
  }
}

let followSwipes = (active, heading, time, state): decision<state> => {
  if active.bearings->Array.length == swipeCount {
    {}
  } else {
    let bearing = CompassGeometry.headingBearingRadians(heading)
    let openingBearing = active.bearings->Array.get(0)->Option.getOr(bearing)
    let bearings = active.bearings->Array.concat([bearing])
    // Round relative to the opener so diagonal packet headings keep their quarter-turn offsets.
    let offsets = bearings->Array.map(heading => {
      let cardinal = CompassGeometry.selectDirection(
        OrthosFloor.cardinals,
        heading -. openingBearing,
      )
      OrthosFloor.cardinals->Array.indexOf(cardinal)
    })
    let pattern =
      swipePatterns->Array.find(pattern =>
        offsets->Array.everyWithIndex((offset, index) =>
          pattern.offsets->Array.get(index) == Some(offset)
        )
      )
    switch pattern {
    | None => {
        ...warnSwipes({...state, octuple: Null.null}, time, "avoidSwipes"),
        diagnostic: InsufficientEvidence,
      }
    | Some(pattern) =>
      let next = {...state, octuple: Null.make({...active, bearings})}
      // A surviving final heading can look like a valid fifth because the packet has no ordinal.
      bearings->Array.length == firstDistinguishableSwipe
        ? warnSwipes(next, time, pattern.messageKey)
        : {state: next}
    }
  }
}

let collectSwipe = ({event, nowMs, state}: context<telegraph>) =>
  switch state.octuple->Null.toOption {
  | Some(active) if nowMs <= active.endsMs => followSwipes(active, event.heading, nowMs, state)
  | _ =>
    switch state.swipeWarning->Null.toOption {
    | Some(warning) if nowMs < warning.untilMs => {}
    | _ => warnSwipes({...state, octuple: Null.null}, nowMs, "avoidSwipes")
    }
  }

let startSwipes = ({event, nowMs, state}: context<cast>): decision<state> => {
  let active = {casterId: event.sourceId, endsMs: nowMs +. event.castTimeMs, bearings: []}
  let retract = state.swipeWarning->Null.toOption->Option.mapOr([], warning => [warning.id])
  {
    state: {...state, octuple: Null.make(active), swipeWarning: Null.null},
    retract,
  }
}

let finishSwipes = ({event, state, world}: context<action>): decision<state> => {
  let resolution = actionExecutionKey(event)
  let otherActor =
    state.octuple
    ->Null.toOption
    ->Option.mapOr(false, active => !world.actor(active.casterId).matches(Some(event.sourceId)))
  if state.lastResolution->Null.toOption == Some(resolution) || otherActor {
    {}
  } else {
    {state: {...state, octuple: Null.null, lastResolution: Null.make(resolution)}}
  }
}

let encounter = OrthosFloor.restarting(
  ~id="ew-deep-dungeon-eureka-orthos-51-60",
  ~zoneId="450",
  ~initialState,
  [
    onCast(
      "hypothermal-combustion",
      {abilityId: One("7EF0"), source: "Orthos Ice Sprite"},
      callout("global.getOut"),
    ),
    onCast("gelid-charge", {abilityId: One("819C"), source: ymir}, stun()),
    OrthosFloor.retaliation("ice-spikes", "C6", ymir),
    onCast(
      "aqua-spear",
      {abilityId: One("7EF4"), source: "Orthos Rockfin"},
      breakLineOfSight(),
      ~options={condition: isTarget},
    ),
    onCast(
      "crab-dribble",
      {abilityId: One("7EE5"), source: "Orthos Big Claw"},
      callout("global.goFront"),
    ),
    zaratan(
      "sewer-water-back",
      One("7EEB"),
      callout("backThenFront", ~options={speechKey: "backThenFrontSpeech"}),
    ),
    zaratan(
      "sewer-water-front",
      One("7EEC"),
      callout("frontThenBack", ~options={speechKey: "frontThenBackSpeech"}),
    ),
    stingray("expulsion", One("81A1"), callout("global.getOut")),
    stingray("electric-whorl", One("81A2"), callout("global.getUnder")),
    cast("bullish-swipe", One("801B"), callout("global.awayFromFront")),
    cast("bullish-swing", One("7C83"), callout("global.getOut")),
    cast("disorienting-groan", One("7C84"), callout("global.getUnder")),
    bindAbility({
      id: "octuple-swipe",
      eventKind: StartsUsing,
      match: octuple,
      postRun: startSwipes,
    }),
    bindCastExtra({
      id: "octuple-telegraph",
      eventKind: StartsUsingExtra,
      match: {id: One("7C7B")},
      postRun: collectSwipe,
    }),
    bindAbility({
      id: "octuple-swipe-cleanup",
      eventKind: ActionEffect,
      match: octuple,
      postRun: finishSwipes,
    }),
    cast("thundercall", One("7C81"), aoe()),
  ],
)

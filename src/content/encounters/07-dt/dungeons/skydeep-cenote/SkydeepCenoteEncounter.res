open EncounterDefinition
module Compass = CompassGeometry

type bubbles = {west: array<string>, east: array<string>}
type state = {
  bubbles: Null.t<bubbles>,
  firstMirror: Null.t<bool>,
  firstThunder: Null.t<bool>,
  seenShatter: bool,
}
type context<'event> = {event: 'event, state: state}
type stateContext = {state: state}
type ceremony = {param1: string}
type ability = {abilityId: string, targetIndex: int}
type extra = {id: string, x: float}
type movement = ActorSetPos
type motionRule = {
  id: string,
  eventKind: movement,
  condition: context<Compass.point> => bool,
  updateState: context<Compass.point> => state,
}
external bindMovement: motionRule => trigger = "%identity"

let featherRay = "Feather Ray"
let firearms = "Firearms"
let maulskull = "Maulskull"
let maulCast = castFrom(maulskull)
let maulwork = Many(["8F47", "8F48", "8F49", "8F4A"])
let middleShatter = abilityId => abilityId == "8F47" || abilityId == "8F48"
let info = {severity: Info}

let initialState = () => {
  bubbles: Null.null,
  firstMirror: Null.null,
  firstThunder: Null.null,
  seenShatter: false,
}

let addBubble = ({event, state}: context<Compass.point>) => {
  let x = Compass.round(event.x)
  let y = Compass.round(event.y)
  switch state.bubbles->Null.toOption {
  | Some(bubbles)
    if [-117.0, -109.0, -101.0, -93.0]->Array.includes(x) && [-164.0, -156.0]->Array.includes(y) =>
    // The current shifts the west or east four cells onto the boss's intercards.
    let westGroup = x < -105.0
    let westCell = x == -117.0 || x == -101.0
    let cell = (y == -164.0 ? "N" : "S") ++ (westCell ? "W" : "E")
    let occupied = westGroup ? bubbles.west : bubbles.east
    if occupied->Array.includes(cell) {
      state
    } else {
      let occupied = occupied->Array.concat([cell])
      let next = westGroup ? {...bubbles, west: occupied} : {...bubbles, east: occupied}
      {...state, bubbles: Null.make(next)}
    }
  | _ => state
  }
}

let rollingCurrent = ({event, state}: context<ability>): decision<state> => {
  let occupied =
    state.bubbles->Null.mapOr([], bubbles =>
      event.abilityId == "8F80" ? bubbles.west : bubbles.east
    )
  let safe = Compass.intercardinals->Array.filter(direction => !Array.includes(occupied, direction))
  let alert = switch safe {
  | [direction] => authoredAlert("safeBubbleCell", ~options={values: dict{"direction": direction}})
  | _ => authoredAlert("avoidShiftingBubbles")
  }
  {state: {...state, bubbles: Null.null}, alerts: [alert]}
}

let announceMirror = ({state}: stateContext): decision<state> => {
  let message = switch state.firstMirror->Null.toOption {
  | None => "northWatchOrb"
  | Some(true) => "northAwayFromOrb"
  | Some(false) => "nearNorthOrb"
  }
  {
    state: {...state, firstMirror: Null.make(false)},
    alerts: [authoredAlert(message, ~options={...info, durationMs: 8000.0})],
  }
}

let announceThunder = ({state}: stateContext): decision<state> => {
  let message = switch state.firstThunder->Null.toOption {
  | None => "global.stackMarker"
  | Some(true) => "stackThree"
  | Some(false) => "stackFive"
  }
  {
    state: {...state, firstThunder: Null.make(false)},
    alerts: [authoredAlert(message, ~options=info)],
  }
}

let stonecarver = ({event}: context<extra>): decision<state> => {
  let x = event.x
  if x == 0.0 || x == 100.0 {
    {diagnostic: InsufficientEvidence}
  } else {
    let leftIsSafe = x > 100.0
    let (message, durationMs) = if event.id == "8F3E" {
      (leftIsSafe ? "global.leftThenRight" : "global.rightThenLeft", 10000.0)
    } else {
      (leftIsSafe ? "knockbackLeftThenRight" : "knockbackRightThenLeft", 11000.0)
    }
    {alerts: [authoredAlert(message, ~options={durationMs: durationMs})]}
  }
}

let firstTarget = ({event}: context<ability>) => event.targetIndex == 0

let encounter = define({
  id: "dt-dungeon-skydeep-cenote",
  zoneId: Zone("4AA"),
  initialState,
  triggers: [
    onCast("immersion", {abilityId: One("8F83"), source: featherRay}, aoe()),
    bindMarker({
      id: "nuisance-wave",
      eventKind: HeadMarker,
      match: {markerId: One("0202")},
      condition: isTarget,
      alert: authoredAlert("lookAwayFromParty", ~options=info),
    }),
    onActionEffect(
      "blowing-bubbles",
      {abilityId: Many(["8F7C", "9783"]), source: featherRay},
      callout("avoidBubbles", ~options=info),
    ),
    bindAbility({
      id: "bubble-bomb",
      eventKind: ActionEffect,
      match: {abilityId: One("8F7F"), source: featherRay},
      condition: firstTarget,
      updateState: ({state}: context<ability>) => {
        ...state,
        bubbles: Null.make({west: [], east: []}),
      },
    }),
    bindMovement({
      id: "collect-bubble-cells",
      eventKind: ActorSetPos,
      condition: ({state}) => Option.isSome(state.bubbles->Null.toOption),
      updateState: addBubble,
    }),
    bindAbility({
      id: "rolling-current",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8F80", "8F81"]), source: featherRay},
      postRun: rollingCurrent,
    }),
    bindSystemLog({
      id: "capture-opening",
      eventKind: SystemLogMessage,
      match: {id: Many(["7DC", "7DD"]), param1: Many(["13A8", "13A9"])},
      updateState: ({event, state}: context<ceremony>) =>
        if event.param1 == "13A8" {
          {...state, firstMirror: Null.make(state.firstMirror->Null.getOr(true))}
        } else {
          {...state, firstThunder: Null.make(state.firstThunder->Null.getOr(true))}
        },
    }),
    onCast("dynamic-dominance", {abilityId: One("8E60"), source: firearms}, aoe()),
    onCast("pummel", {abilityId: One("8E5F"), source: firearms}, tankBuster({})),
    bindAbility({
      id: "mirror-maneuver",
      eventKind: StartsUsing,
      match: {abilityId: One("8E5B"), source: firearms},
      postRun: announceMirror,
    }),
    onActionEffect(
      "artillery",
      {abilityId: One("8E5A"), source: firearms},
      callout("avoidExplodingTiles", ~options=info),
    ),
    maulCast("ashlayer", One("8F67"), aoe()),
    bindAbility({
      id: "deep-thunder",
      eventKind: StartsUsing,
      match: {abilityId: One("8F4F"), source: maulskull},
      postRun: announceThunder,
    }),
    bindCastExtra({
      id: "stonecarver",
      eventKind: StartsUsingExtra,
      match: {id: Many(["8F3E", "8F58"])},
      postRun: stonecarver,
    }),
    maulCast(
      "initial-skullcrush",
      One("8F43"),
      callout("knockbackThenSpread", ~options={...info, durationMs: 6000.0}),
    ),
    bindAbility({
      id: "maulwork",
      eventKind: ActionEffect,
      match: {abilityId: maulwork, source: maulskull},
      condition: firstTarget,
      postRun: ({event}: context<ability>) => {
        let key = middleShatter(event.abilityId) ? "dodgeThenSides" : "dodgeThenMiddle"
        {alerts: [authoredAlert(key, ~options={...info, durationMs: 9000.0})]}
      },
    }),
    bindAbility({
      id: "shatter-followup",
      eventKind: ActionEffect,
      match: {abilityId: maulwork, source: maulskull},
      condition: firstTarget,
      delayMs: Fixed(10000.0),
      postRun: ({event, state}: context<ability>) => {
        let key = middleShatter(event.abilityId) ? "global.sides" : "getMiddle"
        {state: {...state, seenShatter: true}, alerts: [authoredAlert(key)]}
      },
    }),
    bindAbility({
      id: "colossal-impact",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8F60", "8F61"]), source: maulskull},
      alert: authoredAlert("knockbackDirection", ~options={durationMs: 7500.0}),
      resolve: ({event}: context<ability>) =>
        dict{"direction": event.abilityId == "8F60" ? "NE" : "NW"},
    }),
    bindAbility({
      id: "destructive-heat",
      eventKind: StartsUsing,
      match: {abilityId: One("8F65"), source: maulskull},
      condition: ({state}: stateContext) => state.seenShatter,
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("spreadAfter", ~options={...info, durationMs: 7000.0}),
    }),
    bindAbility({
      id: "building-heat",
      eventKind: StartsUsing,
      match: {abilityId: One("8F66"), source: maulskull},
      condition: ({state}: stateContext) => state.seenShatter,
      alert: authoredAlert("stackAfter", ~options={...info, durationMs: 7000.0}),
    }),
  ],
})

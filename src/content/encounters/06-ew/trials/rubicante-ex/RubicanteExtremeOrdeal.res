open EncounterDefinition
module Data = RubicanteExtremeState
module Evidence = PositionEvidence
module Compass = CompassGeometry

type state = Data.state
type ringCapture = {ring: Null.t<Evidence.reference>, round: int}
type effect = {targetId: string, count: string}
type effectContext = {state: state, event: effect, world: Evidence.world}
type cast = {castTimeMs: float}
type ordealContext = {
  state: state,
  nowMs: float,
  event: cast,
  world: Evidence.world,
  capture: ringCapture,
  query: option<Evidence.outcome>,
}

let ordealMatch: executionMatch = {abilityId: One("80E9"), source: Data.boss}
// Match the timeline's default sync allowance around the predicted end of the cast.
let impactAllowanceMs = 2500.0
let clockwise = "00020001"
let heading: Evidence.options = {maxAgeMs: 1000.0, required: "heading"}
let queryTiming: Evidence.timing = {maxAgeMs: 750.0, timeoutMs: 750.0}
let ordealOptions: calloutOptions = {durationMs: 8000.0}

let initialOrdeal = rotations =>
  switch (rotations->Dict.keysToArray->Array.length, rotations->Dict.get("01")) {
  | (2, Some(inner)) =>
    let dir = inner == clockwise ? "N" : "S"
    Some(authoredAlert("maxMelee", ~options={...ordealOptions, values: dict{"dir": dir}}))
  | _ => None
  }

let sixthOrdeal = (snapped, spin) => {
  let turned = spin == clockwise
  switch snapped {
  | "N" => Some(turned ? "S" : "W")
  | "S" => Some(turned ? "E" : "N")
  | _ => None
  }
}

let ordealAlert = (round, rotations, ringHeading) =>
  switch (round, ringHeading) {
  | (1, _) => initialOrdeal(rotations)
  | (_, None) => None
  | (round, Some(ringHeading)) =>
    let snapped = ringHeading->Compass.headingBearingRadians->Compass.direction8
    let snappedBearing =
      Compass.directions8->Array.indexOf(snapped)->Int.toFloat *. (Math.Constants.pi /. 4.0)
    let middle = rotations->Dict.get("02")
    let turnCount = rotations->Dict.keysToArray->Array.length
    switch (round, turnCount, middle) {
    | (2, _, _) =>
      Some(
        authoredAlert(
          Compass.directionMessageKey(Compass.rotate8(snapped, 5.0)),
          ~options=ordealOptions,
        ),
      )
    | (3 | 7, _, _) =>
      let dir = Compass.direction16(snappedBearing +. Math.Constants.pi /. 8.0)
      Some(authoredAlert("maxMeleeShort", ~options={...ordealOptions, values: dict{"dir": dir}}))
    | (4 | 8, 1, Some(middle)) =>
      let amount = middle == clockwise ? 11.0 : 5.0
      let dir = Compass.direction16(snappedBearing +. Math.Constants.pi *. amount /. 8.0)
      Some(authoredAlert(Compass.directionMessageKey(dir), ~options=ordealOptions))
    | (5, _, _) =>
      Some(
        authoredAlert(
          Compass.directionMessageKey(Compass.rotate8(snapped, 3.0)),
          ~options=ordealOptions,
        ),
      )
    | (6, 1, Some(middle)) =>
      sixthOrdeal(snapped, middle)->Option.map(dir => authoredAlert("global.direction." ++ dir))
    | _ => None
    }
  }

let trackRing = ({state, event, world}: effectContext): decision<state> =>
  switch world.actor(Some(event.targetId)).id {
  | None => {}
  | Some(id) =>
    let ring = Null.make(id)
    {state: event.count == "221" ? {...state, middleRing: ring} : {...state, innerRing: ring}}
  }

let trackImpact = ({nowMs, state}: ordealContext) => {
  // An unmatched impact counts the missed cast without replaying its warning.
  let observed =
    state.ordealImpactDeadlineMs->Null.toOption->Option.mapOr(false, deadline => nowMs < deadline)
  {
    ...state,
    ordeal: observed ? state.ordeal : state.ordeal + 1,
    ordealImpactDeadlineMs: Null.null,
    rotations: Dict.make(),
  }
}

let captureRing = ({state, world}: ordealContext): ringCapture => {
  let round = state.ordeal
  let actor = round == 4 || round == 8 ? state.middleRing : state.innerRing
  let ring = round == 1 ? Null.null : world.actor(actor->Null.toOption).reference
  {ring, round}
}

let announceOrdeal = ({state, capture, world, query}: ordealContext): decision<state> => {
  let position = Evidence.sample(world, capture.ring, heading, query)
  let ringHeading = position->Option.flatMap(sample => sample.heading)
  switch ordealAlert(capture.round, state.rotations, ringHeading) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(warning) => {alerts: [warning]}
  }
}

let rules = [
  bindCountedEffect({
    id: "ring-identity",
    eventKind: GainsEffect,
    match: {effectId: One("808"), count: Many(["21E", "21F", "220", "221"])},
    postRun: trackRing,
  }),
  bindMapEffect({
    id: "ring-rotation",
    eventKind: MapEffect,
    match: {flags: Many(["00020001", "00200010"]), location: Many(["01", "02", "03"])},
    updateState: ({state, event}: Data.mapContext) => {
      let rotations = Dict.copy(state.rotations)
      rotations->Dict.set(event.location, event.flags)
      {...state, rotations}
    },
  }),
  bindExecution({
    id: "ordeal-impact",
    eventKind: ActionExecution,
    match: ordealMatch,
    updateState: trackImpact,
  }),
  bindPositionCast({
    id: "ordeal-of-purgation",
    eventKind: StartsUsing,
    match: asCastMatch(ordealMatch),
    updateState: ({nowMs, event, state}: ordealContext) => {
      ...state,
      ordeal: state.ordeal + 1,
      ordealImpactDeadlineMs: Null.make(nowMs +. event.castTimeMs +. impactAllowanceMs),
    },
    capture: captureRing,
    guard: ({state, capture}: ordealContext) => state.ordeal == capture.round,
    request: ({world, capture}: ordealContext) =>
      Evidence.missingPositionRequest(world, [capture.ring], heading, queryTiming),
    postRun: announceOrdeal,
  }),
]

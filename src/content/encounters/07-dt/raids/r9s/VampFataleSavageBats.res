open EncounterDefinition
module Fight = VampFataleSavageState
type state = Fight.state
type batContext = Fight.batContext
type bats = Fight.bats
type batRing = Fight.batRing
let emptyRings = Fight.emptyRings
module Compass = CompassGeometry

// Keep one collection through the outer warning's expiry.
let batCycleMs = 16600.0
let directions = CompassGeometry.directions16

type headingPoint = {x: float, y: float, heading: float}
type destination = {ring: batRing, direction: string}

let batDestination = (point: headingPoint): option<destination> => {
  let distance = Compass.hypot(point.x -. 100.0, point.y -. 100.0)
  if distance >= 16.0 {
    None
  } else {
    let ring: batRing = distance < 8.0 ? Inner : Middle
    let angle = Compass.atan2(point.x -. 100.0, point.y -. 100.0)
    let clockwise = angle -. Compass.pi /. 2.0
    let clockwise = clockwise < -.Compass.pi ? clockwise +. Compass.fullTurn : clockwise
    let difference = Compass.absolute(clockwise -. point.heading)
    let difference =
      difference > Compass.pi *. 1.75
        ? Compass.absolute(difference -. Compass.fullTurn)
        : difference
    let movement = ring == Inner ? 1.5128 : 1.5513
    let endAngle = angle +. movement *. (difference < Compass.pi /. 2.0 ? -1.0 : 1.0)
    let endAngle = if endAngle < -.Compass.pi {
      endAngle +. Compass.fullTurn
    } else if endAngle > Compass.pi {
      endAngle -. Compass.fullTurn
    } else {
      endAngle
    }
    let index = Compass.modulo(Compass.round(8.0 -. 8.0 *. endAngle /. Compass.pi), 16.0)
    Some({ring, direction: Compass.directionAt(directions, index)})
  }
}

let ringBats = (bats: bats, ring: batRing) => ring == Inner ? bats.inner : bats.middle
let withRing = (bats: bats, ring: batRing, entries) =>
  switch ring {
  | Inner => {...bats, inner: entries}
  | Middle => {...bats, middle: entries}
  }

let announce = (ring: batRing) =>
  ({state}: batContext): decision<state> => {
    let bats = ringBats(state.bats, ring)
    let destinations = bats->Array.filterMap(bat => bat.direction->Null.toOption)
    let durationMs = ring == Inner ? 5500.0 : 3400.0
    if (
      destinations->Array.length != bats->Array.length ||
        destinations->Array.length != (ring == Inner ? 2 : 3)
    ) {
      {
        diagnostic: InsufficientEvidence,
        alerts: [authoredAlert("batsUncertain", ~options={severity: Info, durationMs})],
      }
    } else {
      destinations->Array.sort((left, right) =>
        Int.compare(directions->Array.indexOf(left), directions->Array.indexOf(right))
      )
      let directionAt = index => destinations->Array.get(index)->Option.getOr("unknown")
      let values = dict{"first": directionAt(0), "second": directionAt(1), "third": directionAt(2)}
      let key = ring == Inner ? "batsInner" : "batsMiddle"
      {alerts: [authoredAlert(key, ~options={severity: Info, durationMs, values})]}
    }
  }

let track = ({event, state, world}: batContext): decision<state> =>
  switch (
    world.actor(Some(event.id)).id,
    PositionEvidence.inspect(
      world,
      Some(Id(event.id)),
      {maxAgeMs: 30000.0, required: "heading"},
      None,
    ),
  ) {
  | (Some(id), Available({sample: {x, y, heading: ?Some(heading)}})) =>
    let destination = batDestination({x, y, heading})
    let previousRing: batRing =
      state.bats.inner->Array.some(bat => bat.actorId == id) ? Inner : Middle
    let previousBats = ringBats(state.bats, previousRing)
    switch (previousBats->Array.find(bat => bat.actorId == id), destination) {
    | (Some(previous), Some({ring, direction}))
      if ring == previousRing && previous.direction->Null.toOption == Some(direction) => {}
    | (Some(_), _) =>
      let bats =
        previousBats->Array.map(bat => bat.actorId == id ? {...bat, direction: Null.null} : bat)
      {
        diagnostic: InsufficientEvidence,
        state: {...state, bats: withRing(state.bats, previousRing, bats)},
      }
    | (None, Some({ring, direction})) =>
      let bats =
        ringBats(state.bats, ring)->Array.concat([{actorId: id, direction: Null.make(direction)}])
      {state: {...state, bats: withRing(state.bats, ring, bats)}}
    | (None, None) => {}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }

let matchSignal = {category: One("0197"), param1: One("11D1")}
let isBat = ({event}: batContext) => event.id->String.startsWith("4")

let blastBeatStart_rule = bindExtraControl({
  id: "blast-beat-start",
  eventKind: ActorControlExtra,
  match: matchSignal,
  condition: isBat,
  suppressMs: Fixed(batCycleMs),
  updateState: ({state}: batContext) => {...state, bats: emptyRings},
})
let batTracker_rule = bindExtraControl({
  id: "bat-tracker",
  eventKind: ActorControlExtra,
  match: matchSignal,
  condition: isBat,
  postRun: track,
})
let ringWarning = (id, delayMs, ring) =>
  bindExtraControl({
    id,
    eventKind: ActorControlExtra,
    match: matchSignal,
    condition: isBat,
    delayMs: Fixed(delayMs),
    suppressMs: Fixed(batCycleMs),
    postRun: announce(ring),
  })
let blastBeatInner_rule = ringWarning("blast-beat-inner", 4100.0, Fight.Inner)
let blastBeatMiddle_rule = ringWarning("blast-beat-middle", 9700.0, Fight.Middle)
let blastBeatOuter_rule = bindExtraControl({
  id: "blast-beat-outer",
  eventKind: ActorControlExtra,
  match: matchSignal,
  condition: isBat,
  delayMs: Fixed(13200.0),
  suppressMs: Fixed(batCycleMs),
  alert: authoredAlert("goMiddle", ~options={durationMs: 3400.0}),
})

let rules = [
  blastBeatStart_rule,
  batTracker_rule,
  blastBeatInner_rule,
  blastBeatMiddle_rule,
  blastBeatOuter_rule,
]

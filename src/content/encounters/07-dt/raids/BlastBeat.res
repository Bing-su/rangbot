open EncounterDefinition
type batRing = | @as("inner") Inner | @as("middle") Middle
type bat = {actorId: string, direction: Null.t<string>}
type bats = {inner: array<bat>, middle: array<bat>}
let emptyRings = {inner: [], middle: []}
type actor = {id: string}
type context<'state> = {state: 'state, world: PositionEvidence.world, event: actor}
module Compass = CompassGeometry

// Keep one collection through the outer warning's expiry.
let batCycleMs = 16600.0
let directions = CompassGeometry.directions16

type headingPoint = {x: float, y: float, heading: float}
type destination = {ring: batRing, direction: string}

let batDestination = (point: headingPoint): option<destination> => {
  let distance = Math.hypot(point.x -. 100.0, point.y -. 100.0)
  if distance >= 16.0 {
    None
  } else {
    let ring: batRing = distance < 8.0 ? Inner : Middle
    let angle = Math.atan2(~y=point.x -. 100.0, ~x=point.y -. 100.0)
    // Project heading onto the clockwise tangent so +pi and -pi agree.
    let tangent = angle -. Math.Constants.pi /. 2.0
    let clockwise = Math.cos(point.heading -. tangent) > 0.0
    let movement = ring == Inner ? 1.5128 : 1.5513
    let endAngle = clockwise ? angle -. movement : angle +. movement
    Some({ring, direction: Compass.direction16(Compass.headingBearingRadians(endAngle))})
  }
}

let ringBats = (bats: bats, ring: batRing) => ring == Inner ? bats.inner : bats.middle
let withRing = (bats: bats, ring: batRing, entries) =>
  switch ring {
  | Inner => {...bats, inner: entries}
  | Middle => {...bats, middle: entries}
  }

let track = (read, write, {event, state, world}: context<'state>): decision<'state> => {
  let rings = read(state)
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
    let previousRing: batRing = rings.inner->Array.some(bat => bat.actorId == id) ? Inner : Middle
    let previousBats = ringBats(rings, previousRing)
    switch (previousBats->Array.find(bat => bat.actorId == id), destination) {
    | (Some(previous), Some({ring, direction}))
      if ring == previousRing && previous.direction->Null.toOption == Some(direction) => {}
    | (Some(_), _) =>
      let bats =
        previousBats->Array.map(bat => bat.actorId == id ? {...bat, direction: Null.null} : bat)
      {
        diagnostic: InsufficientEvidence,
        state: write(state, withRing(rings, previousRing, bats)),
      }
    | (None, Some({ring, direction})) =>
      let bats =
        ringBats(rings, ring)->Array.concat([{actorId: id, direction: Null.make(direction)}])
      {state: write(state, withRing(rings, ring, bats))}
    | (None, None) => {}
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let matchSignal = {category: One("0197"), param1: One("11D1")}
let isBat = ({event}: context<'state>) => EncounterActors.isNpc(event.id)

let rules = (~read, ~write, ~announce, ~outerKey) => {
  let ringWarning = (id, delayMs, ring, durationMs) =>
    bindExtraControl({
      id,
      eventKind: ActorControlExtra,
      match: matchSignal,
      condition: isBat,
      delayMs: Fixed(delayMs),
      suppressMs: Fixed(batCycleMs),
      postRun: ({state}: context<'state>) =>
        announce(ring, ringBats(read(state), ring), durationMs),
    })
  [
    bindExtraControl({
      id: "blast-beat-start",
      eventKind: ActorControlExtra,
      match: matchSignal,
      condition: isBat,
      suppressMs: Fixed(batCycleMs),
      updateState: ({state}: context<'state>) => write(state, emptyRings),
    }),
    bindExtraControl({
      id: "bat-tracker",
      eventKind: ActorControlExtra,
      match: matchSignal,
      condition: isBat,
      postRun: track(read, write, _),
    }),
    ringWarning("blast-beat-inner", 4100.0, Inner, 5500.0),
    ringWarning("blast-beat-middle", 9700.0, Middle, 3400.0),
    bindExtraControl({
      id: "blast-beat-outer",
      eventKind: ActorControlExtra,
      match: matchSignal,
      condition: isBat,
      delayMs: Fixed(13200.0),
      suppressMs: Fixed(batCycleMs),
      alert: authoredAlert(outerKey, ~options={durationMs: 3400.0}),
    }),
  ]
}

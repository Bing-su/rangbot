open EncounterDefinition
module Compass = CompassGeometry
module Position = ActorPositionEvidence

type state = {inner: array<string>, middle: array<string>, flail: Null.t<Compass.point>}
type stateContext = {state: state}
type ability = {abilityId: string}
type abilityContext = {event: ability}
type npc = {id: string}
type world = {actorPosition: Position.read}
type batContext = {event: npc, state: state, world: world}
type flailContext = {event: Compass.point, state: state}
type ring = Inner | Middle

let initialState = () => {inner: [], middle: [], flail: Null.null}
let boss = "Vamp Fatale"
let cast = castFrom(boss)
let center: Compass.point = {x: 100.0, y: 100.0}
let info = {severity: Info}
let bat: extraControlMatch = {category: One("0197"), param1: One("11D1")}

let flailDirection = point =>
  Compass.bearingRadians(center, point)->Option.flatMap(angle =>
    Compass.directionAtOption(Compass.intercardinals, Compass.floor(angle /. (Compass.pi /. 2.0)))
  )

let flailRange = (point: Compass.point) =>
  Compass.absolute(point.y -. center.y) < 10.0 ? "Near" : "Far"

let flails = ({event: {x, y}, state}: flailContext): decision<state> => {
  let point: Compass.point = {x, y}
  switch state.flail->Null.toOption {
  | None => {state: {...state, flail: Null.make(point)}}
  | Some(previous) =>
    let next = {...state, flail: Null.null}
    switch (flailDirection(previous), flailDirection(point)) {
    | (Some(first), Some(second)) =>
      let values = dict{
        "first": first,
        "second": second,
        "range1": flailRange(previous),
        "range2": flailRange(point),
      }
      {
        state: next,
        alerts: [authoredAlert("flails", ~options={...info, values})],
      }
    | _ => {state: next, diagnostic: InsufficientEvidence}
    }
  }
}

let chooseHalfMoon = matchAbility([
  ("BEB7", "global.rightThenLeft"),
  ("BEB8", "rightMax"),
  ("BEB9", "global.leftThenRight"),
  ("BEBA", "leftMax"),
])

let isBat = ({event}: batContext) => event.id->String.startsWith("4")

let predictBat = (x, y, heading, distance) => {
  let ring = distance < 8.0 ? Inner : Middle
  let angle = Compass.atan2(x -. center.x, y -. center.y)
  let difference = heading -. (angle -. Compass.pi /. 2.0)
  let clockwise = Math.cos(difference) > 0.0
  let travel = ring == Inner ? 1.5128 : 1.5513
  let end = angle +. travel *. (clockwise ? -1.0 : 1.0)
  (ring, Compass.direction16(Compass.headingBearingRadians(end)))
}

let collectBat = ({state, world, event}: batContext) =>
  switch Position.available(world.actorPosition, event.id, 30000.0) {
  | None => state
  | Some({x, y, ?heading}) =>
    let distance = Compass.hypot(x -. center.x, y -. center.y)
    switch heading {
    | Some(heading) if distance < 16.0 =>
      switch predictBat(x, y, heading, distance) {
      | (Inner, direction) => {...state, inner: state.inner->Array.concat([direction])}
      | (Middle, direction) => {...state, middle: state.middle->Array.concat([direction])}
      }
    | _ => state
    }
  }

let announceBats = (ring, key, durationMs, {state}: batContext): decision<state> => {
  let (directions, next) = switch ring {
  | Inner => (state.inner, {...state, inner: []})
  | Middle => (state.middle, {...state, middle: []})
  }
  let options = {...info, durationMs}
  switch directions->Array.get(0) {
  | None => {
      state: next,
      diagnostic: InsufficientEvidence,
      alerts: [authoredAlert("avoidBats", ~options)],
    }
  | Some(first) =>
    let second = directions->Array.get(1)->Option.getOr("Unknown")
    let values = dict{"first": first, "second": second}
    if ring == Middle {
      values->Dict.set("third", directions->Array.get(2)->Option.getOr("Unknown"))
    }
    {state: next, alerts: [authoredAlert(key, ~options={...options, values})]}
  }
}

let batWave = (ring, id, key, delayMs, durationMs) =>
  bindExtraControl({
    id,
    eventKind: ActorControlExtra,
    match: bat,
    condition: isBat,
    delayMs: Fixed(delayMs),
    suppressMs: Fixed(1000.0),
    postRun: announceBats(ring, key, durationMs, _),
  })

let encounter = define({
  id: "dt-raid-r9n",
  zoneId: Zone("528"),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: [
    bindMarker({
      id: "party-stack",
      eventKind: HeadMarker,
      match: {markerId: One("0131")},
      response: stack(),
    }),
    bindMarker({
      id: "huge-buster",
      eventKind: HeadMarker,
      match: {markerId: One("0289")},
      condition: isTarget,
      response: tankBuster({}),
    }),
    onCast("personal-spread", {abilityId: One("B348")}, spread(), ~options={condition: isTarget}),
    onCast(
      "flaying-fry",
      {abilityId: Many(["B362", "B363"]), source: boss},
      spread(),
      ~options={condition: isTarget},
    ),
    onActionEffect(
      "aetherletting-lines",
      {abilityId: One("B348")},
      callout("lines", ~options=info),
      ~suppressMs=1000.0,
    ),
    cast("raidwide", Many(["B361", "B33E", "B340", "B341", "B344", "B333"]), aoe()),
    bindAbility({
      id: "half-moon",
      eventKind: StartsUsing,
      match: {abilityId: Many(chooseHalfMoon.keys), source: boss},
      postRun: ({event}: abilityContext) =>
        switch chooseHalfMoon.get(event.abilityId) {
        | None => {}
        | Some(key) => {alerts: [authoredAlert(key, ~options=info)]}
        },
    }),
    cast("vamp-stomp", One("B34A"), callout("global.getOut")),
    bindExtraControl({
      id: "bat-collect",
      eventKind: ActorControlExtra,
      match: bat,
      condition: isBat,
      updateState: collectBat,
    }),
    batWave(Inner, "blast-beat-inner", "batInner", 4100.0, 5500.0),
    batWave(Middle, "blast-beat-middle", "batMiddle", 9700.0, 3400.0),
    bindExtraControl({
      id: "blast-beat-outer",
      eventKind: ActorControlExtra,
      match: bat,
      condition: isBat,
      delayMs: Fixed(13200.0),
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("middle", ~options={durationMs: 3400.0}),
    }),
    cast("penetrating-pitch", One("B364"), callout("global.healerGroups", ~options=info)),
    bindCastExtra({
      id: "plummet",
      eventKind: StartsUsingExtra,
      match: {id: One("B33B")},
      postRun: flails,
    }),
  ],
})

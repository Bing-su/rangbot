open EncounterDefinition
module Compass = CompassGeometry
type state = {bats: BlastBeat.bats, flail: Null.t<Compass.point>}
type ability = {abilityId: string}
type abilityContext = {event: ability}
type flailContext = {event: Compass.point, state: state}

let initialState = () => {bats: BlastBeat.emptyRings, flail: Null.null}
let boss = "Vamp Fatale"
let cast = castFrom(boss)
let center: Compass.point = {x: 100.0, y: 100.0}
let info = {severity: Info}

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

let announceBats = (ring: BlastBeat.batRing, bats: array<BlastBeat.bat>, durationMs): decision<
  state,
> => {
  let directions = bats->Array.filterMap(bat => bat.direction->Null.toOption)
  let key = ring == Inner ? "batInner" : "batMiddle"
  let options = {...info, durationMs}
  switch directions->Array.get(0) {
  | None => {
      diagnostic: InsufficientEvidence,
      alerts: [authoredAlert("avoidBats", ~options)],
    }
  | Some(first) =>
    let second = directions->Array.get(1)->Option.getOr("Unknown")
    let values = dict{"first": first, "second": second}
    if ring == Middle {
      values->Dict.set("third", directions->Array.get(2)->Option.getOr("Unknown"))
    }
    {alerts: [authoredAlert(key, ~options={...options, values})]}
  }
}

let batRules = BlastBeat.rules(
  ~read=(state: state) => state.bats,
  ~write=(state: state, bats) => {...state, bats},
  ~announce=announceBats,
  ~outerKey="middle",
)

let encounter = define({
  id: "dt-raid-r9n",
  zoneId: Zone("528"),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: [
    onHeadMarker("party-stack", One("0131"), stack()),
    onHeadMarker("huge-buster", One("0289"), tankBuster(), ~condition=isTarget),
    onCast("personal-spread", {abilityId: One("B348")}, spread(), ~condition=isTarget),
    onCast(
      "flaying-fry",
      {abilityId: Many(["B362", "B363"]), source: boss},
      spread(),
      ~condition=isTarget,
    ),
    onActionExecution(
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
    cast("penetrating-pitch", One("B364"), callout("global.healerGroups", ~options=info)),
    bindCastExtra({
      id: "plummet",
      eventKind: StartsUsingExtra,
      match: {id: One("B33B")},
      postRun: flails,
    }),
  ]->Array.concat(batRules),
})

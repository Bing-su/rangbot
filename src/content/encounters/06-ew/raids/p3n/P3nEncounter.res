open EncounterDefinition
module Compass = CompassGeometry

@tag("stage")
type eye =
  | @as("idle") Idle({})
  | @as("first") First({flightAtMs: float})
  | @as("second") Second({flightAtMs: float, firstBearing: Null.t<float>})
type state = {eye: eye}
type castEvent = {castTimeMs: float, heading: option<Compass.logCoordinate>}
type eyeContext = {event: castEvent, nowMs: float, state: state}
type flight = {nowMs: float}
type player = {isRole: string => bool, isJob: string => bool}
type world = {player: player}
type sunbirdContext = {world: world}

let source = "Phoinix"
let cast = castFrom(source)
let initialState = () => {eye: Idle({})}

// The second and third impacts land at 15.8–16.1s and 17.8–18.1s after takeoff.
let firstBoundaryMs = 15000.0
let secondBoundaryMs = 16950.0

let ashenEye = ({event, nowMs, state}: eyeContext): decision<state> => {
  let failed: decision<state> = {state: initialState(), diagnostic: InsufficientEvidence}
  let bearing = () => event.heading->Compass.measured->Option.map(Compass.headingBearingRadians)
  switch state.eye {
  | Idle(_) => {}
  | First({flightAtMs}) =>
    let impact = nowMs -. flightAtMs +. event.castTimeMs
    if impact >= firstBoundaryMs {
      failed
    } else {
      {state: {eye: Second({flightAtMs, firstBearing: bearing()->Null.fromOption})}}
    }
  | Second({flightAtMs, firstBearing}) =>
    let impact = nowMs -. flightAtMs +. event.castTimeMs
    if impact >= secondBoundaryMs {
      failed
    } else if impact < firstBoundaryMs {
      {}
    } else {
      switch (bearing(), firstBearing->Null.toOption) {
      | (Some(last), Some(first)) => {
          state: initialState(),
          alerts: [
            authoredAlert(
              "ashenEye",
              ~options={
                values: dict{
                  "first": Compass.direction4(last +. Compass.pi),
                  "second": Compass.direction4(first),
                },
              },
            ),
          ],
        }
      | _ => failed
      }
    }
  }
}

let encounter = define({
  id: "ew-raid-p3n",
  zoneId: Zone("3EE"),
  initialState,
  triggers: [
    cast("rotating-fireplume", One("6698"), callout("startMiddle", ~options={severity: Info})),
    cast(
      "central-fireplume",
      One("6696"),
      callout("outOfMiddle", ~options={severity: Info, durationMs: 8000.0}),
    ),
    cast("raidwide", Many(["66B8", "66A9"]), aoe()),
    bindAbility({
      id: "heat-of-condemnation",
      eventKind: StartsUsing,
      match: {abilityId: One("66B2"), source},
      suppressMs: Fixed(1000.0),
      response: tankCleave(~options={severity: Alert}, ()),
    }),
    bindMarker({
      id: "darkened-fire",
      eventKind: HeadMarker,
      match: {markerId: Many(["010C", "010D", "010E", "010F"])},
      condition: isTarget,
      alert: authoredAlert("standOnDarkenedFire"),
    }),
    cast("right-cinderwing", One("66B4"), goLeft()),
    cast("left-cinderwing", One("66B5"), goRight()),
    cast("trail-of-condemnation", One("66AD"), callout("avoidCharge")),
    bindCombatantName({
      id: "sunbird-spawn",
      eventKind: AddedCombatant,
      match: {name: "Sunbird"},
      suppressMs: Fixed(1000.0),
      postRun: ({world: {player}}: sunbirdContext) => {
        let pullsAdds = player.isRole("tank") || player.isJob("BLU")
        {alerts: [authoredAlert(pullsAdds ? "separateSunbirds" : "global.killAdds")]}
      },
    }),
    bindAbility({
      id: "fledgling-flight",
      eventKind: ActionEffect,
      match: {abilityId: One("66AA"), source, targetIndex: 0},
      // The same Ashen Eye cast appears four times. Start counting with the flight.
      updateState: ({nowMs}: flight) => {eye: First({flightAtMs: nowMs})},
    }),
    bindAbility({
      id: "ashen-eye",
      eventKind: StartsUsing,
      match: {abilityId: One("66AB"), source: "Sparkfledged"},
      postRun: ashenEye,
    }),
    cast("devouring-brand", One("669E"), callout("splitIntercardinals")),
    bindMarker({
      id: "spread-marker",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      condition: isTarget,
      response: spread(~options={severity: Info}, ()),
    }),
  ],
})

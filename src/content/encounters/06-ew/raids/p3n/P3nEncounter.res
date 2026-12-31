open EncounterDefinition
module Compass = CompassGeometry

@tag("stage")
type eye =
  | @as("idle") Idle({})
  | @as("first") First({flightAtMs: float})
  | @as("second") Second({flightAtMs: float, firstBearing: Null.t<float>})
type castEvent = {castTimeMs: float, heading: option<Compass.logCoordinate>}
type player = {isRole: string => bool, isJob: string => bool}
type world = {player: player}
type sunbirdContext = {world: world}

let source = "Phoinix"
let cast = castFrom(source)
let idle = () => Idle({})

// The second and third impacts land at 15.8–16.1s and 17.8–18.1s after takeoff.
let firstBoundaryMs = 15000.0
let secondBoundaryMs = 16950.0

let ashenEye = ({event, nowMs, localState}: Mechanic.context<eye, castEvent>): Mechanic.decision<
  eye,
> => {
  let failed: Mechanic.decision<eye> = {localState: idle(), diagnostic: InsufficientEvidence}
  let bearing = () => event.heading->Compass.measured->Option.map(Compass.headingBearingRadians)
  switch localState {
  | Idle(_) => {}
  | First({flightAtMs}) =>
    let impact = nowMs -. flightAtMs +. event.castTimeMs
    if impact >= firstBoundaryMs {
      failed
    } else {
      {localState: Second({flightAtMs, firstBearing: bearing()->Null.fromOption})}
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
          localState: idle(),
          alerts: [
            authoredAlert(
              "ashenEye",
              ~options={
                values: dict{
                  "first": Compass.direction4(last +. Math.Constants.pi),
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
  triggers: [
    cast("rotating-fireplume", One("6698"), callout("startMiddle", ~options=info)),
    cast(
      "central-fireplume",
      One("6696"),
      callout("outOfMiddle", ~options={severity: Info, durationMs: 8000.0}),
    ),
    cast("raidwide", Many(["66B8", "66A9"]), aoe()),
    onCast(
      "heat-of-condemnation",
      {abilityId: One("66B2"), source},
      tankCleave(~options={severity: Alert}, ()),
      ~suppressMs=1000.0,
    ),
    onHeadMarker(
      "darkened-fire",
      Many(["010C", "010D", "010E", "010F"]),
      callout("standOnDarkenedFire"),
      ~condition=isTarget,
    ),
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
    Mechanic.make(
      ~id="ashen-eye",
      ~initial=idle,
      [
        Mechanic.execution({
          match: {abilityId: One("66AA"), source},
          // The same Ashen Eye cast appears four times. Start counting with the flight.
          collect: ({nowMs}) => First({flightAtMs: nowMs}),
        }),
        Mechanic.cast({
          match: {abilityId: One("66AB"), source: "Sparkfledged"},
          postRun: ashenEye,
        }),
      ],
    ),
    cast("devouring-brand", One("669E"), callout("splitIntercardinals")),
    onHeadMarker("spread-marker", One("008B"), spread(~options=info, ()), ~condition=isTarget),
  ],
})

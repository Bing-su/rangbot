open EncounterDefinition
module Compass = CompassGeometry

type crossing = {heading: float}
type crossingContext = {event: crossing}

let source = "Black Cat"
let cast = castFrom(source)
let leap = (id, abilityId, key) =>
  cast(id, One(abilityId), callout(key, ~options={severity: Info, durationMs: 10500.0}))

let encounter = casts(
  ~id="dt-raid-r1n",
  ~zoneId="4C9",
  [
    R1nMouser.rule,
    cast("paw-left-right", One("9309"), leftThenRight(~options={durationMs: 9500.0}, ())),
    cast("paw-right-left", One("930C"), rightThenLeft(~options={durationMs: 9500.0}, ())),
    bindCastExtra({
      id: "crossing",
      eventKind: StartsUsingExtra,
      match: {id: One("9311")},
      suppressMs: Fixed(5000.0),
      postRun: ({event}: crossingContext) => {
        let even = Float.mod(Compass.round(4.0 -. 4.0 *. event.heading /. Compass.pi), 2.0) == 0.0
        let key = even ? "intercardsCards" : "cardsIntercards"
        {alerts: [authoredAlert(key, ~options={severity: Info})]}
      },
    }),
    bindAbilitySources({
      id: "elevate",
      eventKind: StartsUsing,
      match: {abilityId: One("9317"), sources: Many(["Black Cat", "Copy Cat"])},
      condition: isTarget,
      alert: authoredAlert("uncrackedTile", ~options={severity: Info}),
    }),
    cast("bloody-scratch", One("9340"), aoe(~options={severity: Info}, ())),
    cast("biscuit-maker", One("934A"), tankBuster()),
    cast("stack", Many(["933C", "9319"]), stack()),
    leap("leaping-west-west-east", "931F", "leapingWestWestEast"),
    leap("leaping-west-east-west", "9320", "leapingWestEastWest"),
    leap("leaping-east-west-east", "9321", "leapingEastWestEast"),
    leap("leaping-east-east-west", "9322", "leapingEastEastWest"),
    cast("shockwave", One("931D"), knockback()),
  ],
)

open EncounterDefinition
open! DsrState
module Rules = DsrRules

let rotation = (first: Compass.point, second: Compass.point) =>
  Compass.atan2(
    first.y *. second.x -. first.x *. second.y,
    first.y *. second.y +. first.x *. second.x,
  )

let startingGiga = (boss: headedPoint, first: Compass.point) => {
  let theta = Compass.absolute(Compass.atan2(first.x, first.y)) +. Compass.absolute(boss.heading)
  if Float.mod(Compass.round(theta *. 180.0 /. Compass.pi), 180.0) == 0.0 {
    "front"
  } else {
    let radius = Compass.hypot(boss.x -. first.x, boss.y -. first.y)
    let facing: Compass.point = {
      x: Compass.round(radius *. Math.sin(boss.heading)),
      y: Compass.round(radius *. Math.cos(boss.heading)),
    }
    let start = rotation(facing, first)
    if start < 0.0 {
      "backLeft"
    } else if start > 0.0 {
      "backRight"
    } else {
      "unknown"
    }
  }
}

let updateGiga = (state: giga, event: event) =>
  switch (event.abilityId, Input.point(event.x, event.y), event.heading) {
  | ("6D99", Some(point), Compass.Measured(heading)) => {
      center: {x: point.x -. center.x, y: point.y -. center.y, heading},
    }
  | ("6D99", _, _) => {}
  | ("6D9A", Some(point), _) => {...state, first: {x: point.x -. center.x, y: point.y -. center.y}}
  | (_, Some(point), _) => {...state, second: {x: point.x -. center.x, y: point.y -. center.y}}
  | _ => state
  }
let personalTrinity = ({event, world} as context: context) =>
  isYou(context) && world.player.isRole("tank") && event.durationMs > 10000.0

let gigaflare_postRun = ({state, event}: context): Rules.decision => {
  let giga = updateGiga(state.giga, event)
  switch (giga.center, giga.first, giga.second) {
  | (Some(boss), Some(first), Some(second)) =>
    let radians = rotation(first, second)
    let alerts = if radians == 0.0 {
      []
    } else {
      let values = dict{
        "start": startingGiga(boss, first),
        "rotation": radians < 0.0 ? "clockwise" : "counterclock",
      }
      [authoredAlert("gigaflare.directions", ~options={...Rules.info, durationMs: 10000.0, values})]
    }
    {state: {...state, giga: {}}, alerts}
  | _ => {state: {...state, giga}}
  }
}

let rules = [
  bindCountedEffect({
    id: "flames-of-ascalon",
    eventKind: GainsEffect,
    match: {effectId: One("808"), count: One("12A")},
    alert: authoredAlert("global.getOut"),
  }),
  bindCountedEffect({
    id: "ice-of-ascalon",
    eventKind: GainsEffect,
    match: {effectId: One("808"), count: One("12B")},
    alert: authoredAlert("global.getIn"),
  }),
  bindCountedEffect({
    id: "trinity-dark-resist",
    eventKind: GainsEffect,
    match: {effectId: One("C40"), count: One("02")},
    condition: personalTrinity,
    alert: authoredAlert("darkResist.text"),
  }),
  bindCountedEffect({
    id: "trinity-light-resist",
    eventKind: GainsEffect,
    match: {effectId: One("C3F"), count: One("02")},
    condition: personalTrinity,
    delayMs: Fixed(2500.0),
    alert: authoredAlert("lightResist.text"),
  }),
  bindAbility({
    id: "gigaflare",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6D99", "6D9A", "6DD2"]), source: dragonKing},
    postRun: gigaflare_postRun,
  }),
]

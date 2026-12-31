open EncounterDefinition
module Fight = R11sState
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
type weapon = Fight.weapon

let weapons = Map.fromArray([
  ("11D1", Fight.HealerGroups),
  ("11D2", Fight.Stack),
  ("11D3", Fight.Protean),
])
let weaponType = param => weapons->Map.get(param)->Option.getOrThrow

let faces = (weapon: weapon, x, y) => {
  // Weapon axes are undirected. Either end can point toward the next target.
  let bearing = Math.atan2(~y=weapon.x -. x, ~x=weapon.y -. y)
  Float.mod(Math.abs(bearing -. weapon.heading), Math.Constants.pi) < 0.1
}

let weaponOrder = (weapons: array<weapon>): option<(weapon, weapon, weapon)> =>
  switch weapons->Array.find(weapon => faces(weapon, 100.0, 100.0)) {
  | None => None
  | Some(first) =>
    let remaining = weapons->Array.filter(weapon => weapon.id != first.id)
    switch remaining->Array.find(weapon => faces(weapon, first.x, first.y)) {
    | None => None
    | Some(second) =>
      remaining
      ->Array.find(weapon => weapon.id != second.id)
      ->Option.map(third => (first, second, third))
    }
  }

let weaponAt = (world: Fight.world, event: Fight.event): option<weapon> =>
  switch PositionEvidence.inspect(
    Fight.evidenceWorld(world),
    Some(Id(event.id)),
    {maxAgeMs: 30000.0, required: "heading"},
    None,
  ) {
  | Available({sample: {x, y, sampledAtMs, heading: ?Some(heading)}}) =>
    Some({x, y, heading, sampledAtMs, id: event.id, kind: weaponType(event.param1)})
  | _ => None
  }

let weaponMatch = {
  category: One("0197"),
  param1: Many(weapons->Map.keys->Array.fromIterator),
}

let earlyWeapon = bindExtraControl({
  id: "trophy-weapons-early",
  eventKind: ActorControlExtra,
  match: weaponMatch,
  condition: ({state, event, world}: context) =>
    state.weaponMechCount == 1 &&
      weaponAt(world, event)->Option.mapOr(false, weapon => faces(weapon, 100.0, 100.0)),
  suppressMs: Fixed(9999000.0),
  postRun: ({event, world}: context) =>
    switch Fight.latestPosition(world, event.id)->Option.flatMap(Fight.bearingFromCenter) {
    | None => {diagnostic: InsufficientEvidence}
    | Some(bearing) =>
      let values = dict{
        "direction": Fight.direction8(bearing),
        "mechanic": weaponType(event.param1)->Fight.weaponKey,
      }
      {alerts: [authoredAlert("weaponEarly", ~options={severity: Info, values})]}
    },
})

type openingCapture = {actor: Null.t<PositionEvidence.reference>}
type openingContext = {...Fight.context, capture: openingCapture}
let actorId = (event: Fight.event) => event.id

let openingWeapons = bindInstancedExtraControl({
  id: "trophy-weapons",
  eventKind: ActorControlExtra,
  match: weaponMatch,
  condition: ({state}: context) => state.weaponMechCount < 2,
  instance: actorId,
  capture: ({event, world}: context) => {actor: world.actor(Some(event.id)).reference},
  delayMs: Computed(({state}: context) => state.weaponMechCount == 0 ? 100.0 : 10600.0),
  guard: ({event, world, capture}: openingContext) =>
    world.actor(Some(event.id)).matchesReference(capture.actor),
  postRun: ({event, state, world}: context) =>
    switch weaponAt(world, event) {
    | None => {diagnostic: InsufficientEvidence}
    | Some(weapon) =>
      let weapons =
        state.weapons->Array.filter(entry => entry.id != weapon.id)->Array.concat([weapon])
      if weapons->Array.length < 3 {
        {state: {...state, weapons}}
      } else {
        let next = {...state, weapons: [], weaponMechCount: state.weaponMechCount + 1}
        switch weaponOrder(weapons) {
        | None => {state: next, diagnostic: InsufficientEvidence}
        | Some((first, second, third)) =>
          let values = dict{
            "first": Fight.weaponKey(first.kind),
            "second": Fight.weaponKey(second.kind),
            "third": Fight.weaponKey(third.kind),
          }
          {
            state: next,
            alerts: [
              authoredAlert("weaponOrder", ~options={severity: Info, durationMs: 20900.0, values}),
            ],
          }
        }
      }
    },
})

type timing = {delay: float, duration: float}
let timings = [
  {delay: 0.0, duration: 8700.0},
  {delay: 4700.0, duration: 5100.0},
  {delay: 5800.0, duration: 5100.0},
  {delay: 6900.0, duration: 5100.0},
  {delay: 8000.0, duration: 5100.0},
  {delay: 9100.0, duration: 5100.0},
]
type ultimateCapture = {index: int}
type ultimateContext = {...Fight.context, capture: ultimateCapture}
let timing = (capture: ultimateCapture) => timings->Array.get(capture.index - 2)

let ultimateWeapons = bindInstancedExtraControl({
  id: "ultimate-trophy-weapons",
  eventKind: ActorControlExtra,
  match: weaponMatch,
  condition: ({state}: context) => state.weaponMechCount >= 2 && state.weaponMechCount < 8,
  instance: actorId,
  capture: ({state}: context) => {index: state.weaponMechCount},
  delayMs: Computed(
    ({capture}: ultimateContext) => timing(capture)->Option.mapOr(0.0, entry => entry.delay),
  ),
  postRun: ({event, state, capture}: ultimateContext) =>
    switch timing(capture) {
    | None => {diagnostic: InsufficientEvidence}
    | Some({duration}) =>
      let kind = weaponType(event.param1)
      let mechanic = Fight.weaponKey(kind)
      // Timing uses receipt state. Follow-up instructions use execution state.
      let key = if state.weaponMechCount == 7 {
        "weaponBait"
      } else if state.weaponMechCount > 3 && kind != Stack {
        "weaponMove"
      } else {
        "weaponType" ++ mechanic
      }
      {
        state: {...state, weaponMechCount: state.weaponMechCount + 1},
        alerts: [
          authoredAlert(
            key,
            ~options={
              severity: Info,
              durationMs: duration,
              countdownMs: duration,
              values: dict{"mechanic": mechanic},
            },
          ),
        ],
      }
    },
})

let rules = [ultimateWeapons, earlyWeapon, openingWeapons]

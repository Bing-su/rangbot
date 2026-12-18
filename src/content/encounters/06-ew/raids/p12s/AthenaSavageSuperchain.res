open EncounterDefinition
module Fight = AthenaSavageState
module Compass = CompassGeometry
module Evidence = PositionEvidence
type state = Fight.state
type context = Fight.context
type orb = Fight.orb
type tileCapture = {actors: array<Null.t<Evidence.reference>>}
type tileContext = Fight.captured<tileCapture>
type routeAssignment = {dir: string, orb: orb, distance: float}

let direction8 = CompassGeometry.direction8
let directions8 = CompassGeometry.directions8

let athena = Fight.athena
let orbIds = ["16176", "16177", "16178", "16179", "16180"]
let orbEffects = Map.fromArray([
  ("16176", "destination"),
  ("16177", "out"),
  ("16178", "in"),
  ("16179", "protean"),
  ("16180", "partners"),
])
let center: Compass.point = {x: 100.0, y: 100.0}
let superchainOrb: combatantMatch = {npcNameId: One("12377"), npcBaseId: Many(orbIds)}
let tileFreshness: Evidence.options = {maxAgeMs: 2000.0}
let anchorTiles =
  ["NW", "NE", "SW", "SE"]->Array.flatMap(dir => ["inside" ++ dir, "outside" ++ dir])

let distanceSquared = (first: orb, second: orb) => {
  let x = first.x -. second.x
  let y = first.y -. second.y
  x *. x +. y *. y
}

let pole = (orb: orb) => orb.y > 100.0 ? "S" : "N"
let formation = (orb: orb) =>
  orb.effect == "protean" || orb.effect == "partners" ? Some(orb.effect) : None
let byEffect = (orbs: array<orb>, effect) => orbs->Array.find(orb => orb.effect == effect)
let bearing = (orb: orb) => Compass.bearingRadians(center, {x: orb.x, y: orb.y})

let firstChain = ({state}: context): decision<state> => {
  let orbs = state.chain.orbs->Array.slice(~end=3)
  let aim = byEffect(orbs, "destination")->Option.flatMap(bearing)
  let proximity = orbs->Array.find(orb => orb.effect == "in" || orb.effect == "out")
  let party = orbs->Array.filterMap(formation)->Array.get(0)
  switch (aim, proximity, party) {
  | (Some(aim), Some(proximity), Some(party)) => {
      alerts: [
        authoredAlert(
          "chainOneFirst",
          ~options={
            values: dict{
              "direction": direction8(aim),
              "proximity": proximity.effect,
              "party": party,
            },
          },
        ),
      ],
    }
  | _ => {}
  }
}

let secondChain = ({state}: context): decision<state> => {
  let first = byEffect(state.chain.orbs->Array.slice(~end=3), "destination")
  let orbs = state.chain.orbs->Array.slice(~start=3, ~end=7)
  let destinations = orbs->Array.filter(orb => orb.effect == "destination")
  switch (
    first,
    destinations->Array.get(0),
    destinations->Array.get(1),
    byEffect(orbs, "in"),
    byEffect(orbs, "out"),
  ) {
  | (Some(first), Some(north), Some(south), Some(inside), Some(outside)) =>
    let difference = dest =>
      Math.abs(distanceSquared(dest, inside) -. 561.3101) -.
      Math.abs(distanceSquared(dest, outside) -. 561.3101)
    let northDifference = difference(north)
    if northDifference *. difference(south) >= 0.0 {
      {}
    } else {
      let next = northDifference < 0.0 ? north : south
      switch (bearing(first), bearing(next)) {
      | (Some(start), Some(next)) =>
        let rotation = mod(
          directions8->Array.indexOf(direction8(next)) -
          directions8->Array.indexOf(direction8(start)) + 8,
          8,
        )
        if rotation == 2 || rotation == 6 {
          let assignment = state.engrave2->Null.toOption->Option.getOr("unknown")
          let rotation = rotation == 2 ? "clock" : "counter"
          {
            alerts: [
              authoredAlert(
                "chainOneSecond",
                ~options={
                  durationMs: 8000.0,
                  values: dict{"rotation": rotation, "assignment": assignment},
                },
              ),
            ],
          }
        } else {
          {}
        }
      | _ => {}
      }
    }
  | _ => {}
  }
}

let finalChain = ({state}: context): decision<state> => {
  let orbs = state.chain.orbs->Array.slice(~start=7, ~end=10)
  switch (byEffect(orbs, "destination"), byEffect(orbs, "in"), byEffect(orbs, "out")) {
  | (Some(destination), Some(inside), Some(outside)) =>
    let movement =
      distanceSquared(inside, destination) > distanceSquared(outside, destination)
        ? "inOut"
        : "outIn"
    let assignment = state.engrave2->Null.toOption->Option.getOr("unknown")
    {
      alerts: [
        authoredAlert(
          "chainOneThird",
          ~options={
            durationMs: 5500.0,
            values: dict{"movement": movement, "assignment": assignment},
          },
        ),
      ],
    }
  | _ => {}
  }
}

let twoARoutes = (orbs: array<orb>): Null.t<Fight.twoA> => {
  let destinations = orbs->Array.filter(orb => orb.effect == "destination")
  let north = destinations->Array.find(orb => orb.y < 95.0)
  let south = destinations->Array.find(orb => orb.y > 105.0)
  let moves = orbs->Array.filter(orb => formation(orb)->Option.isSome)
  switch (north, south, moves->Array.length) {
  | (Some(north), Some(south), 2) =>
    let assignments =
      moves->Array.flatMap(orb => [
        {dir: "N", orb, distance: distanceSquared(orb, north)},
        {dir: "S", orb, distance: distanceSquared(orb, south)},
      ])
    let first = assignments->Array.find(entry => entry.distance < 100.0)
    let second = assignments->Array.find(entry => entry.distance > 1000.0)
    switch (first, second) {
    | (Some(first), Some(second)) =>
      formation(second.orb)
      ->Option.map(formation => {Fight.first: first.dir, second: second.dir, formation})
      ->Null.fromOption
    | _ => Null.null
    }
  | _ => Null.null
  }
}

let twoBRays = ({state, event}: context): decision<state> =>
  switch state.chain.secondTwoB->Null.toOption {
  | None => {alerts: [authoredAlert("avoidLineCleaves")]}
  | Some(second) =>
    let lane = switch Compass.measured(event.x) {
    | None => "avoid"
    | Some(x) =>
      let x = Math.round(x)
      let outsideEast = x < 92.0 || (x > 100.0 && x <= 108.0)
      outsideEast == (second.direction == "E") ? "outside" : "inside"
    }
    {
      alerts: [
        authoredAlert(
          "chainTwoBRay",
          ~options={values: dict{"party": second.formation, "lane": lane}},
        ),
      ],
    }
  }

let inChain = ({state}: context) =>
  Fight.inPhase(state, "superchain1") ||
  Fight.inPhase(state, "superchain2a") ||
  Fight.inPhase(state, "superchain2b")

let rememberOrb = ({state, event, world}: context) =>
  switch (
    orbEffects->Map.get(event.npcBaseId),
    world.actor(Some(event.id)).id,
    Compass.measured(event.x),
    Compass.measured(event.y),
  ) {
  | (Some(effect), Some(id), Some(x), Some(y))
    if !(state.chain.orbs->Array.some(orb => orb.id == id)) =>
    let orb: orb = {id, x, y, effect}
    {...state, chain: {...state.chain, orbs: state.chain.orbs->Array.concat([orb])}}
  | _ => state
  }
let orbsReady = (phase, count) =>
  ({state}: context) => Fight.inPhase(state, phase) && state.chain.orbs->Array.length == count
let rememberTwoA = ({state}: context) => {
  ...state,
  chain: {...state.chain, twoA: twoARoutes(state.chain.orbs)},
}

let warnTwoBFirst = ({state}: context): decision<state> =>
  switch byEffect(state.chain.orbs->Array.slice(~end=4), "in") {
  | Some(orb) =>
    let side = pole(orb)
    {
      state: {...state, chain: {...state.chain, firstTwoB: Null.make(side)}},
      alerts: [authoredAlert("global.direction." ++ side)],
    }
  | None => {}
  }

let partyOrb = (orbs: array<orb>) =>
  orbs
  ->Array.find(orb => formation(orb)->Option.isSome)
  ->Option.flatMap(orb => formation(orb)->Option.map(party => (orb, party)))

let warnTwoBSecond = ({state}: context): decision<state> =>
  switch partyOrb(state.chain.orbs->Array.slice(~start=4, ~end=8)) {
  | Some((orb, party)) =>
    let direction = orb.x > 100.0 ? "E" : "W"
    let secondTwoB: Fight.twoB = {direction, formation: party}
    let key = direction ++ state.chain.firstTwoB->Null.toOption->Option.getOr("")
    {
      state: {...state, chain: {...state.chain, secondTwoB: Null.make(secondTwoB)}},
      alerts: [
        authoredAlert(
          "chainTwoBSecond",
          ~options={durationMs: 8000.0, values: dict{"key": key, "party": party}},
        ),
      ],
    }
  | None => {}
  }

let warnTwoBThird = ({state}: context): decision<state> =>
  switch partyOrb(state.chain.orbs->Array.slice(~start=8, ~end=13)) {
  | Some((orb, party)) =>
    let direction = pole(orb) == "N" ? "S" : "N"
    {
      alerts: [
        authoredAlert(
          "chainTwoBThird",
          ~options={durationMs: 6000.0, values: dict{"direction": direction, "party": party}},
        ),
      ],
    }
  | None => {}
  }

let fourthParadeigma = ({state}: context) => state.paradeigma == 4
let inTwoB = ({state}: context) => Fight.inPhase(state, "superchain2b")
let rememberTile = ({state, event, world}: context) =>
  switch world.actor(Some(event.sourceId)).id {
  | Some(id) if !(state.chain.tiles->Array.includes(id)) => {
      ...state,
      chain: {...state.chain, tiles: state.chain.tiles->Array.concat([id])},
    }
  | _ => state
  }

let tilesReady = ({state}: tileContext) =>
  Fight.inPhase(state, "superchain2b") && state.chain.tiles->Array.length == 7
let captureTiles = ({state, world}: tileContext): tileCapture => {
  actors: state.chain.tiles->Array.map(id => world.actor(Some(id)).reference),
}

let requestTiles = ({capture}: tileContext) => Some(
  PositionQueryFields.actors({
    actorIds: capture.actors->Array.filterMap(ref =>
      ref->Null.toOption->Option.map(actor => actor.id)
    ),
    maxAgeMs: 2000.0,
    timeoutMs: 600.0,
  }),
)

let warnTile = (context: tileContext): decision<state> => {
  let safe = Set.fromArray(anchorTiles)
  context.capture.actors->Array.forEach(actor =>
    switch Evidence.sample(
      Fight.evidenceWorld(context.world),
      actor,
      tileFreshness,
      context.query,
    ) {
    | Some(position) =>
      let side = position.x >= 100.0 ? "E" : "W"
      let direction = position.y < 100.0 ? "N" : "S"
      let lane = position.y < 90.0 || position.y > 110.0 ? "outside" : "inside"
      let _ = safe->Set.delete(lane ++ direction ++ side)
    | None => ()
    }
  )
  let key = switch safe->Set.values->Array.fromIterator {
  | [tile] => tile
  | _ => "sampleAvoid"
  }
  {alerts: [authoredAlert(key)]}
}

let sampleWarning = bindPositionTether({
  id: "sample-warning",
  eventKind: Tether,
  match: {id: One("00E8"), target: athena},
  condition: tilesReady,
  capture: captureTiles,
  delayMs: Fixed(1000.0),
  task: {policy: KeepPending, cancelOn: {triggerId: One("athena-phase")}},
  request: requestTiles,
  postRun: warnTile,
})

let rules = [
  bindCombatant({
    id: "superchain-orbs",
    eventKind: AddedCombatant,
    match: superchainOrb,
    condition: inChain,
    updateState: rememberOrb,
  }),
  bindCombatant({
    id: "superchain-one-first",
    eventKind: AddedCombatant,
    match: superchainOrb,
    condition: orbsReady("superchain1", 3),
    suppressMs: Fixed(500.0),
    postRun: firstChain,
  }),
  bindCombatant({
    id: "superchain-one-second",
    eventKind: AddedCombatant,
    match: superchainOrb,
    condition: orbsReady("superchain1", 7),
    delayMs: Fixed(4500.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("athena-phase")}},
    postRun: secondChain,
  }),
  bindCombatant({
    id: "superchain-one-third",
    eventKind: AddedCombatant,
    match: superchainOrb,
    condition: orbsReady("superchain1", 10),
    delayMs: Fixed(9100.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("athena-phase")}},
    postRun: finalChain,
  }),
  bindCombatant({
    id: "superchain-two-a",
    eventKind: AddedCombatant,
    match: superchainOrb,
    condition: orbsReady("superchain2a", 10),
    updateState: rememberTwoA,
  }),
  bindCombatant({
    id: "superchain-two-b-first",
    eventKind: AddedCombatant,
    match: superchainOrb,
    condition: orbsReady("superchain2b", 4),
    suppressMs: Fixed(500.0),
    postRun: warnTwoBFirst,
  }),
  bindCombatant({
    id: "superchain-two-b-second",
    eventKind: AddedCombatant,
    match: superchainOrb,
    condition: orbsReady("superchain2b", 8),
    delayMs: Fixed(4500.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("athena-phase")}},
    postRun: warnTwoBSecond,
  }),
  bindAbility({
    id: "superchain-two-b-ray",
    eventKind: StartsUsing,
    match: {abilityId: One("82EE"), source: "Anthropos"},
    condition: fourthParadeigma,
    suppressMs: Fixed(1000.0),
    postRun: twoBRays,
  }),
  bindCombatant({
    id: "superchain-two-b-third",
    eventKind: AddedCombatant,
    match: superchainOrb,
    condition: orbsReady("superchain2b", 13),
    delayMs: Fixed(13600.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("athena-phase")}},
    postRun: warnTwoBThird,
  }),
  bindTether({
    id: "sample-tile",
    eventKind: Tether,
    match: {id: One("00E8"), target: athena},
    condition: inTwoB,
    updateState: rememberTile,
  }),
]->Array.concat([sampleWarning])

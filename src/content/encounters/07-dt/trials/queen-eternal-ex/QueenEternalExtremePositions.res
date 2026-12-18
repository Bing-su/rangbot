open EncounterDefinition
module Data = QueenEternalExtremeState
module Evidence = PositionEvidence
module Positions = PositionQueryFields
module Compass = CompassGeometry

type player = {matches: string => bool}
type world = {...Evidence.world, player: player}
type tether = {sourceId: string, targetId: string, source: string, id: string}
type capture = {actor: Null.t<Evidence.reference>}
type context = {
  state: Data.state,
  world: world,
  event: tether,
  capture: capture,
  query: option<Positions.outcome>,
}
type assignment = {sourceId: string, name: string, laser: string, side: string}

let evidenceView = (value: world) => (value :> Evidence.world)

let center: Compass.point = {x: 100.0, y: 100.0}
let sides = ["north", "east", "south", "west"]
let laserAge: Evidence.options = {maxAgeMs: 15000.0}
let iceEvidence: Evidence.options = {maxAgeMs: 2500.0}
let iceQueryTiming: Evidence.timing = {maxAgeMs: 1000.0, timeoutMs: 750.0}
let info = {severity: Info}

let laserPosition = (coronation: Data.coronation, link: Data.link, world: world): option<
  Compass.point,
> => {
  let target = Null.make(link.target)
  switch Evidence.sample(evidenceView(world), target, laserAge, None) {
  | Some(position) => Some({x: position.x, y: position.y})
  | None =>
    let id = link.target.id
    let actor = world.actor(Some(id))
    if !actor.matchesReference(target) {
      None
    } else {
      coronation.samples
      ->Array.find(sample =>
        sample.actor.id == id && actor.matchesReference(Null.make(sample.actor))
      )
      ->Option.map(sample => {Compass.x: sample.x, y: sample.y})
    }
  }
}

let laserAssignments = (coronation: Data.coronation, world): array<assignment> =>
  coronation.links->Array.filterMap(link => {
    let bearing =
      laserPosition(coronation, link, world)->Option.flatMap(Compass.bearingRadians(center, _))
    bearing->Option.flatMap(bearing => {
      let index = mod(Float.toInt(Math.round(bearing *. 2.0 /. Compass.pi)) + 4, 4)
      switch (sides->Array.get(index), sides->Array.get(mod(index + link.offset + 4, 4))) {
      | (Some(laser), Some(side)) => Some({sourceId: link.sourceId, name: link.name, laser, side})
      | _ => None
      }
    })
  })

let coronationDecision = (state: Data.state, world: world): decision<Data.state> => {
  let coronation = state.coronation
  if coronation.announced || coronation.links->Array.length != 8 {
    {state: state}
  } else {
    let assignments = laserAssignments(coronation, world)
    let personal = assignments->Array.find(assignment => world.player.matches(assignment.sourceId))
    let partner =
      personal->Option.flatMap(person =>
        assignments->Array.find(assignment =>
          assignment !== person && assignment.laser == person.laser
        )
      )
    let complete =
      assignments->Array.length >= 8 && Option.isSome(personal) && Option.isSome(partner)
    if !complete && coronation.scanning {
      {state: state}
    } else {
      let next = {...state, coronation: {...coronation, announced: true}}
      let cue = switch (personal, partner) {
      | (Some(personal), Some(partner)) if complete && partner.name != "" =>
        authoredAlert(
          "laserAssignment",
          ~options={
            ...info,
            values: dict{
              "laser": personal.laser,
              "side": personal.side,
              "partner": partner.name,
            },
          },
        )
      | _ => authoredAlert("laserUnknown", ~options=info)
      }
      {state: next, alerts: [cue]}
    }
  }
}

let resetLasers = ({state}: context) => {...state, coronation: Data.emptyCoronation(true)}
let requestScan = (_: context) => Some(
  Positions.npc({bnpcId: 18043.0, maxAgeMs: 1500.0, timeoutMs: 1200.0}),
)

let receiveScan = ({state, world, query}: context): decision<Data.state> => {
  let samples = switch query->Positions.positions {
  | Some(positions) if positions->Array.length == 4 =>
    positions->Array.filterMap(sample =>
      world.actor(Some(sample.actorId)).reference
      ->Null.toOption
      ->Option.map(actor => {Data.actor, x: sample.x, y: sample.y})
    )
  | _ => []
  }
  coronationDecision({...state, coronation: {...state.coronation, scanning: false, samples}}, world)
}

let tetherLaser = ({state, world, event}: context): decision<Data.state> => {
  let coronation = state.coronation
  let source = world.actor(Some(event.sourceId)).id
  let target = world.actor(Some(event.targetId)).reference->Null.toOption
  switch (source, target) {
  | (Some(sourceId), Some(target))
    if !(coronation.links->Array.some(link => link.sourceId == sourceId)) =>
    let link: Data.link = {
      sourceId,
      target,
      name: event.source,
      offset: event.id == "010E" ? -1 : 1,
    }
    coronationDecision(
      {...state, coronation: {...coronation, links: coronation.links->Array.concat([link])}},
      world,
    )
  | _ => {}
  }
}

let personal = ({event, world}: context) => world.player.matches(event.targetId)
let captureIce = ({event, world}: context): capture => {
  actor: world.actor(Some(event.sourceId)).reference,
}
let guardIce = ({capture, world}: context) =>
  capture.actor->Null.mapOr(true, actor =>
    world.actor(Some(actor.id)).matchesReference(capture.actor)
  )
let requestIce = ({world, capture}: context) =>
  capture.actor == Null.null
    ? None
    : Evidence.missingPositionRequest(
        evidenceView(world),
        [capture.actor],
        iceEvidence,
        iceQueryTiming,
      )

let warnIce = ({world, capture, query}: context): decision<Data.state> => {
  let key = switch Evidence.sample(evidenceView(world), capture.actor, iceEvidence, query) {
  | None => "iceTetherUnknown"
  | Some(point) => point.x < 100.0 ? "iceTetherEast" : "iceTetherWest"
  }
  {alerts: [authoredAlert(key, ~options=info)]}
}

let coronationScan = bindPositionCast({
  id: "coronation-scan",
  eventKind: StartsUsing,
  match: {abilityId: One("A013"), source: "Queen Eternal"},
  updateState: resetLasers,
  task: {key: _ => "coronation", policy: ReplacePending},
  request: requestScan,
  postRun: receiveScan,
})

let coronationTether = bindTether({
  id: "coronation-tether",
  eventKind: Tether,
  match: {id: Many(["010E", "010F"])},
  postRun: tetherLaser,
})

let iceTether = bindPositionTether({
  id: "ice-pillar-tether",
  eventKind: Tether,
  match: {id: One("0039")},
  condition: personal,
  capture: captureIce,
  guard: guardIce,
  request: requestIce,
  postRun: warnIce,
})

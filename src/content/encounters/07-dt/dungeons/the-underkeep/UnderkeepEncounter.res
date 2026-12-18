open EncounterDefinition
module Evidence = PositionEvidence

type followup = | @as("laser") Laser | @as("orb") Orb
type state = {
  turrets: array<string>,
  tethers: dict<Null.t<Evidence.reference>>,
  orbs: array<string>,
  moveAfter: Null.t<followup>,
}
type march = {first: string, second: string, moveAfter: Null.t<followup>}
type stateContext = {state: state}
type actorLink = {sourceId: string, targetId: string}
type cast = {sourceId: string, abilityId: string}
type map = {location: string}
type mapContext = {event: map, state: state}
type tetherContext = {event: actorLink, state: state, world: Evidence.world}
type cloneCapture = {clone: Null.t<Evidence.reference>}
type bisectorContext = {
  event: cast,
  state: state,
  capture: cloneCapture,
  world: Evidence.world,
  query: option<Evidence.outcome>,
}
type targeted = {targetId: string, target: string}
type targetContext = {event: targeted, world: targetWorld}

let gargant = "Gargant"
let gargantCast = castFrom(gargant)
let soldier = "Soldier S0"
let soldierCast = castFrom(soldier)
let valia = "Valia Pira"
let valiaCast = castFrom(valia)
let turret = "Coordinate Turret"
let mapFlags = One("00020001")
let turretLocations = ["1F", "21", "23", "25"]
let orbLocations = [
  "0D",
  "0E",
  "10",
  "11",
  "12",
  "13",
  "14",
  "15",
  "16",
  "17",
  "18",
  "19",
  "1A",
  "1C",
]
let safeTurretQuadrants = Map.fromArray([
  ("21,23", "SW"),
  ("1F,23", "SE"),
  ("21,25", "NW"),
  ("1F,25", "NE"),
])

let marchPatterns = Map.fromArray([
  ("16,1A", {first: "SE", second: "NE", moveAfter: Null.null}),
  ("0E,17", {first: "NW", second: "NE", moveAfter: Null.null}),
  ("15,16", {first: "NW", second: "NE", moveAfter: Null.null}),
  ("13,15", {first: "SW", second: "NW", moveAfter: Null.null}),
  ("0E,10,19", {first: "SE", second: "NE", moveAfter: Null.make(Laser)}),
  ("11,16,18", {first: "NE", second: "SE", moveAfter: Null.make(Orb)}),
  ("12,14,15", {first: "SE", second: "NE", moveAfter: Null.make(Orb)}),
  ("0D,1A,1C", {first: "NE", second: "SE", moveAfter: Null.make(Laser)}),
])

let headingEvidence: Evidence.options = {required: "heading", maxAgeMs: 1000.0}
let initialState = () => {turrets: [], tethers: Dict.make(), orbs: [], moveAfter: Null.null}
let layoutKey = (locations, observed) =>
  locations->Array.filter(location => observed->Array.includes(location))->Array.join(",")

let resolveBisector = ({event, world, state, capture, query}: bisectorContext): decision<state> => {
  let next = {...state, tethers: Dict.make()}
  let heading = switch capture.clone->Null.toOption {
  | None => None
  | Some(_) =>
    Evidence.sample(world, capture.clone, headingEvidence, query)->Option.flatMap(sample =>
      sample.heading
    )
  }
  switch heading {
  | None => {state: next, diagnostic: InsufficientEvidence}
  | Some(heading) =>
    let facing = CompassGeometry.direction8(CompassGeometry.headingBearingRadians(heading))
    let safe = CompassGeometry.rotate8(facing, event.abilityId == "A89B" ? 2.0 : -2.0)
    {
      state: next,
      alerts: [authoredAlert("safeHalf", ~options={values: dict{"direction": safe}})],
    }
  }
}

let bisector = bindPositionExecution({
  id: "sector-bisector",
  eventKind: ActionExecution,
  match: {abilityId: Many(["A89B", "A89C"]), source: soldier},
  suppressMs: Fixed(8000.0),
  task: {cancelOn: DungeonArena.cancelOnOpening},
  capture: ({event, state}: bisectorContext) => {
    clone: state.tethers->Dict.get(event.sourceId)->Option.getOr(Null.null),
  },
  request: ({world, capture}: bisectorContext) =>
    Evidence.missingPositionRequest(
      world,
      [capture.clone],
      headingEvidence,
      {maxAgeMs: 1000.0, timeoutMs: 1000.0},
    ),
  postRun: resolveBisector,
})

let resolveOrderedFire = ({state}: stateContext): decision<state> => {
  let alert = switch safeTurretQuadrants->Map.get(layoutKey(turretLocations, state.turrets)) {
  | None => authoredAlert("global.spread", ~options={severity: Alert})
  | Some(direction) =>
    authoredAlert("spreadQuadrant", ~options={values: dict{"direction": direction}})
  }
  {state: {...state, turrets: []}, alerts: [alert]}
}

let moveKey = move =>
  switch move {
  | Laser => "laser"
  | Orb => "orb"
  }

let coordinateMarch = ({state}: stateContext): decision<state> => {
  let pattern = marchPatterns->Map.get(layoutKey(orbLocations, state.orbs))
  let next = {
    ...state,
    orbs: [],
    moveAfter: pattern->Option.mapOr(Null.null, pattern => pattern.moveAfter),
  }
  switch pattern {
  | None =>
    let count = state.orbs->Array.length
    {
      state: next,
      diagnostic: InsufficientEvidence,
      alerts: count == 2 || count == 3
        ? [authoredAlert("global.dirUnknown", ~options={durationMs: 9000.0})]
        : [],
    }
  | Some({first, second, moveAfter}) =>
    let values = dict{"first": first, "second": second}
    let message = switch moveAfter->Null.toOption {
    | None => "marchRoute"
    | Some(move) =>
      values->Dict.set("move", moveKey(move))
      "marchRouteThenMove"
    }
    {state: next, alerts: [authoredAlert(message, ~options={durationMs: 9000.0, values})]}
  }
}

let moveAfter = (id, match, reason) =>
  bindExecution({
    id,
    eventKind: ActionExecution,
    match,
    condition: ({state}: stateContext) => state.moveAfter->Null.toOption == Some(reason),
    updateState: ({state}: stateContext) => {...state, moveAfter: Null.null},
    alert: authoredAlert("global.move", ~options=info),
  })

let encounter = define({
  id: "dt-dungeon-the-underkeep",
  zoneId: Zone("4F2"),
  initialState,
  triggers: [
    DungeonArena.opening(Many(["1433", "1435", "1436"]), initialState),
    gargantCast("chilling-chirp", One("A633"), aoe()),
    gargantCast("almighty-racket", One("A632"), getBehind()),
    bindExtraControl({
      id: "aerial-ambush",
      eventKind: ActorControlExtra,
      match: {category: One("003F"), param1: One("1C")},
      alert: authoredAlert("watchForDash", ~options=info),
    }),
    onCast(
      "sedimentary-debris",
      {abilityId: One("A898"), source: gargant},
      spread(),
      ~condition=isTarget,
    ),
    gargantCast("trap-jaws", One("A634"), tankBuster()),
    soldierCast("field-of-scorn", One("A653"), aoe()),
    soldierCast("thunderous-slash", One("A880"), tankBuster()),
    bindMapEffect({
      id: "collect-turrets",
      eventKind: MapEffect,
      match: {flags: mapFlags, location: Many(turretLocations)},
      condition: ({event, state}: mapContext) => !Array.includes(state.turrets, event.location),
      updateState: ({event, state}: mapContext) => {
        ...state,
        turrets: state.turrets->Array.concat([event.location]),
      },
    }),
    bindAbility({
      id: "ordered-fire",
      eventKind: StartsUsing,
      match: {abilityId: One("A64C"), source: soldier},
      delayMs: Fixed(500.0),
      task: {cancelOn: DungeonArena.cancelOnOpening},
      postRun: resolveOrderedFire,
    }),
    bindTether({
      id: "collect-clone-tether",
      eventKind: Tether,
      match: {id: One("0147"), target: soldier},
      updateState: ({event, state, world}: tetherContext) => {
        let tethers = Dict.copy(state.tethers)
        tethers->Dict.set(event.sourceId, world.actor(Some(event.targetId)).reference)
        {...state, tethers}
      },
    }),
    bisector,
    bindAbility({
      id: "entropic-sphere",
      eventKind: StartsUsing,
      match: {abilityId: One("A61D"), source: valia},
      updateState: ({state}: stateContext) => {...state, orbs: [], moveAfter: Null.null},
      response: aoe(),
    }),
    onCast(
      "electray",
      {abilityId: One("A87A"), source: turret},
      callout("dodgeWallTurrets", ~options=info),
      ~condition=({state}: stateContext) => Option.isNone(state.moveAfter->Null.toOption),
      ~suppressMs=2000.0,
    ),
    valiaCast("electric-field", One("A617"), callout("spreadExpandingCones", ~options=info)),
    valiaCast("neutralize-front-lines", One("A6F2"), callout("behindAndSpread")),
    bindAbility({
      id: "deterrent-pulse",
      eventKind: StartsUsing,
      match: {abilityId: One("A62C"), source: valia},
      condition: ({event, world}: targetContext) =>
        event.target != "" && !isTarget({event: {targetId: event.targetId}, world}),
      alert: authoredAlert("lineStackOn", ~options=info),
      resolve: ({event}: targetContext) => dict{"player": event.target},
    }),
    bindMapEffect({
      id: "collect-coordinate-orbs",
      eventKind: MapEffect,
      match: {flags: mapFlags, location: Many(orbLocations)},
      condition: ({event, state}: mapContext) => !Array.includes(state.orbs, event.location),
      updateState: ({event, state}: mapContext) => {
        ...state,
        orbs: state.orbs->Array.concat([event.location]),
      },
    }),
    bindAbility({
      id: "coordinate-march",
      eventKind: StartsUsing,
      match: {abilityId: One("A611"), source: valia},
      delayMs: Fixed(500.0),
      task: {cancelOn: DungeonArena.cancelOnOpening},
      postRun: coordinateMarch,
    }),
    moveAfter("move-after-wall-laser", {abilityId: One("A87A"), source: turret}, Laser),
    moveAfter("move-after-orb", {abilityId: One("A6F1"), source: "Coordinate Bit"}, Orb),
  ],
})

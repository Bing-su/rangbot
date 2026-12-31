open EncounterDefinition
module Mechanics = FinalVerseMechanics

type blaze = {
  frontBack: string,
  mode: Mechanics.mode,
  origins: Mechanics.origins,
}
type state = {
  offerings: dict<float>,
  blaze: Null.t<blaze>,
  boundsCasts: int,
  walls: array<int>,
  combo: Mechanics.combo,
  hellishEarth: bool,
  eruptions: int,
  sinBearer: bool,
}
type player = {matches: string => bool, hasCapability: string => bool}
type world = {player: player}
type context<'event> = {event: 'event, state: state, world: world}
type stateContext = {state: state}
type cast = {abilityId: string}
type wallCast = {x: float, y: float, heading: float}

let initialState = () => {
  offerings: Dict.make(),
  blaze: Null.null,
  boundsCasts: 0,
  walls: [],
  combo: Mechanics.emptyCombo,
  hellishEarth: false,
  eruptions: 0,
  sinBearer: false,
}

let blazeSide = blaze =>
  switch blaze.origins {
  | Unavailable | Collecting(_) => "unknown"
  | Resolved(side) => (side == Mechanics.West) == (blaze.frontBack == "front") ? "left" : "right"
  }

let wallsNeeded = cast =>
  switch cast {
  | 1 | 3 => 4
  | 2 | 4 | 5 => 2
  | _ => 0
  }

let unknown = "Unknown"
let singleWall = (dir, inOut) =>
  authoredAlert("wallSingle", ~options={severity: Info, values: dict{"dir": dir, "inOut": inOut}})
let doubleWall = (dir1, dir2, inOut) =>
  authoredAlert(
    "wallDouble",
    ~options={severity: Info, values: dict{"dir1": dir1, "dir2": dir2, "inOut": inOut}},
  )

let wallAdvice = (walls, inOut) =>
  switch walls {
  | [first, second] =>
    let direction =
      Mechanics.wallDodge(first, second)->Option.mapOr(unknown, dodge =>
        Mechanics.direction(dodge.safe)
      )
    singleWall(direction, inOut)
  | [first, _, third, fourth] =>
    let dodge = Mechanics.wallDodge(first, third)->Option.orElse(Mechanics.wallDodge(first, fourth))
    switch dodge {
    | None => doubleWall(unknown, unknown, inOut)
    | Some(dodge) =>
      let safe = Mechanics.direction(dodge.safe)
      let opposite = Mechanics.direction(Mechanics.wrapWallSector(dodge.safe + 6))
      dodge.clockwise ? doubleWall(opposite, safe, inOut) : doubleWall(safe, opposite, inOut)
    }
  | _ => singleWall(unknown, inOut)
  }

let startBlaze = ({event, state}: context<cast>) => {
  let ability = event.abilityId
  let mode: Mechanics.mode = ability == "AC4F" || ability == "AC50" ? Abyssal : Scourging
  let frontBack = ability == "AC4F" || ability == "AEFD" ? "front" : "back"
  {...state, blaze: Null.make({mode, frontBack, origins: Collecting([])})}
}

let observeBlaze = ({event, state}: context<Mechanics.exaflare>): decision<state> =>
  switch state.blaze->Null.toOption {
  | None => {}
  | Some(blaze) =>
    switch Mechanics.observeOrigin(blaze.origins, blaze.mode, event) {
    | None => {}
    | Some(origins) =>
      let blaze = {...blaze, origins}
      let next = {...state, blaze: Null.make(blaze)}
      switch origins {
      | Collecting(_) => {state: next}
      | Resolved(_) | Unavailable =>
        let values = dict{"frontBack": blaze.frontBack, "leftRight": blazeSide(blaze)}
        {state: next, alerts: [authoredAlert("abyssalPreview", ~options={severity: Info, values})]}
      }
    }
  }

let dodgeBlaze = ({state}: stateContext): decision<state> => {
  let blaze = state.blaze->Null.toOption
  let frontBack = blaze->Option.mapOr("unknown", blaze => blaze.frontBack)
  let leftRight = blaze->Option.mapOr("unknown", blazeSide)
  let values = dict{"frontBack": frontBack, "leftRight": leftRight}
  {
    state: {...state, blaze: Null.null},
    alerts: [authoredAlert("abyssalDodge", ~options={durationMs: 14000.0, values})],
  }
}

let observeWalls = ({event, state}: context<wallCast>): decision<state> => {
  let needed = wallsNeeded(state.boundsCasts)
  if state.walls->Array.length >= needed || (event.x == 0.0 && event.y == 0.0) {
    {}
  } else {
    let location: CompassGeometry.point = {x: event.x, y: event.y}
    switch CompassGeometry.bearingRadians(Mechanics.center, location)->Option.map(
      Mechanics.wallSector,
    ) {
    | Some(observed) if !(state.walls->Array.includes(observed)) =>
      let walls = state.walls->Array.concat([observed])
      let next = {...state, walls}
      if walls->Array.length < needed {
        {state: next}
      } else {
        let heading = CompassGeometry.headingBearingRadians(event.heading)->Mechanics.wallSector
        let dodge = switch Mechanics.wrapWallSector(heading - observed) {
        | 0 => "in"
        | 6 => "out"
        | _ => "unknown"
        }
        {state: next, alerts: [wallAdvice(walls, dodge)]}
      }
    | _ => {}
    }
  }
}

let checkpoint = (id, abilityId, boundsCasts) =>
  bindExecution({
    id,
    eventKind: ActionExecution,
    match: {abilityId, source: Mechanics.eater},
    // A checkpoint can supply missed casts, but cannot undo a later observed cast.
    updateState: ({state}: stateContext) =>
      state.boundsCasts < boundsCasts ? {...state, boundsCasts} : state,
  })

let triggers = [
  bindAbility({
    id: "blaze-pattern",
    eventKind: StartsUsing,
    match: {abilityId: Many(["AC4F", "AC50", "AEFD", "AEFE"]), source: Mechanics.grief},
    updateState: startBlaze,
  }),
  bindCastExtra({
    id: "blaze-positions",
    eventKind: AbilityExtra,
    match: {id: One("AC53")},
    postRun: observeBlaze,
  }),
  bindAbility({
    id: "blaze-dodge",
    eventKind: StartsUsing,
    match: {abilityId: Many(["AC54", "AC56"]), source: Mechanics.grief},
    suppressMs: Fixed(1000.0),
    postRun: dodgeBlaze,
  }),
  bindAbility({
    id: "bounds-start",
    eventKind: StartsUsing,
    match: {abilityId: One("AC59"), source: Mechanics.eater},
    updateState: ({state}: stateContext) => {
      ...state,
      boundsCasts: state.boundsCasts + 1,
      walls: [],
    },
  }),
  checkpoint("bounds-checkpoint-shackles", Many(["AC72", "AF01"]), 1),
  checkpoint("bounds-checkpoint-crime-and-punishment", One("AC86"), 2),
  bindCastExtra({
    id: "bounds-walls",
    eventKind: StartsUsingExtra,
    match: {id: One("AC5A")},
    postRun: observeWalls,
  }),
  bindExecution({
    id: "bounds-cleanup",
    eventKind: ActionExecution,
    match: {abilityId: Many(["AC5B", "AC5C"]), source: Mechanics.eater},
    updateState: ({state}: stateContext) => {...state, walls: []},
  }),
]

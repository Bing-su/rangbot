open EncounterDefinition
module Mechanics = FinalVerseMechanics

type blaze = {
  frontBack: string,
  mode: Mechanics.mode,
  origins: Mechanics.origins,
}
type pattern = {blaze: Null.t<blaze>}
let emptyPattern = () => {blaze: Null.null}
type bounds = {boundsCasts: int, walls: array<int>}
type cast = {abilityId: string}
type wallCast = {x: float, y: float, heading: float}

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

let startBlaze = ({event}: Mechanic.context<pattern, cast>) => {
  let ability = event.abilityId
  let mode: Mechanics.mode = ability == "AC4F" || ability == "AC50" ? Abyssal : Scourging
  let frontBack = ability == "AC4F" || ability == "AEFD" ? "front" : "back"
  {blaze: Null.make({mode, frontBack, origins: Collecting([])})}
}

let observeBlaze = (
  {event, localState}: Mechanic.context<pattern, Mechanics.exaflare>,
): Mechanic.decision<pattern> =>
  switch localState.blaze->Null.toOption {
  | None => {}
  | Some(blaze) =>
    switch Mechanics.observeOrigin(blaze.origins, blaze.mode, event) {
    | None => {}
    | Some(origins) =>
      let blaze = {...blaze, origins}
      let next = {blaze: Null.make(blaze)}
      switch origins {
      | Collecting(_) => {localState: next}
      | Resolved(_) | Unavailable =>
        let values = dict{"frontBack": blaze.frontBack, "leftRight": blazeSide(blaze)}
        {
          localState: next,
          alerts: [authoredAlert("abyssalPreview", ~options={severity: Info, values})],
        }
      }
    }
  }

let dodgeBlaze = ({localState}: Mechanic.context<pattern, cast>): Mechanic.decision<pattern> => {
  let blaze = localState.blaze->Null.toOption
  let frontBack = blaze->Option.mapOr("unknown", blaze => blaze.frontBack)
  let leftRight = blaze->Option.mapOr("unknown", blazeSide)
  let values = dict{"frontBack": frontBack, "leftRight": leftRight}
  {
    localState: emptyPattern(),
    alerts: [authoredAlert("abyssalDodge", ~options={durationMs: 14000.0, values})],
  }
}

let observeWalls = ({event, localState}: Mechanic.context<bounds, wallCast>): Mechanic.decision<
  bounds,
> => {
  let needed = wallsNeeded(localState.boundsCasts)
  if localState.walls->Array.length >= needed || (event.x == 0.0 && event.y == 0.0) {
    {}
  } else {
    let location: CompassGeometry.point = {x: event.x, y: event.y}
    switch CompassGeometry.bearingRadians(Mechanics.center, location)->Option.map(
      Mechanics.wallSector,
    ) {
    | Some(observed) if !(localState.walls->Array.includes(observed)) =>
      let walls = localState.walls->Array.concat([observed])
      let next = {...localState, walls}
      if walls->Array.length < needed {
        {localState: next}
      } else {
        let heading = CompassGeometry.headingBearingRadians(event.heading)->Mechanics.wallSector
        let dodge = switch Mechanics.wrapWallSector(heading - observed) {
        | 0 => "in"
        | 6 => "out"
        | _ => "unknown"
        }
        {localState: next, alerts: [wallAdvice(walls, dodge)]}
      }
    | _ => {}
    }
  }
}

let checkpoint = (id, abilityId, boundsCasts) =>
  Mechanic.execution({
    id,
    match: {abilityId, source: Mechanics.eater},
    // A checkpoint can supply missed casts, but cannot undo a later observed cast.
    collect: ({localState}: Mechanic.context<bounds, cast>) =>
      localState.boundsCasts < boundsCasts ? {...localState, boundsCasts} : localState,
  })

let triggers = [
  Mechanic.make(
    ~id="blaze",
    ~initial=emptyPattern,
    [
      Mechanic.cast({
        id: "blaze-pattern",
        match: {abilityId: Many(["AC4F", "AC50", "AEFD", "AEFE"]), source: Mechanics.grief},
        collect: startBlaze,
      }),
      Mechanic.hitExtra({
        id: "blaze-positions",
        match: {id: One("AC53")},
        postRun: observeBlaze,
      }),
      Mechanic.cast({
        id: "blaze-dodge",
        match: {abilityId: Many(["AC54", "AC56"]), source: Mechanics.grief},
        suppressMs: 1000.0,
        postRun: dodgeBlaze,
      }),
    ],
  ),
  Mechanic.make(
    ~id="bounds",
    ~initial=() => {boundsCasts: 0, walls: []},
    [
      Mechanic.cast({
        id: "bounds-start",
        match: {abilityId: One("AC59"), source: Mechanics.eater},
        collect: ({localState}: Mechanic.context<bounds, cast>) => {
          boundsCasts: localState.boundsCasts + 1,
          walls: [],
        },
      }),
      checkpoint("bounds-checkpoint-shackles", Many(["AC72", "AF01"]), 1),
      checkpoint("bounds-checkpoint-crime-and-punishment", One("AC86"), 2),
      Mechanic.castExtra({
        id: "bounds-walls",
        match: {id: One("AC5A")},
        postRun: observeWalls,
      }),
      Mechanic.execution({
        id: "bounds-cleanup",
        match: {abilityId: Many(["AC5B", "AC5C"]), source: Mechanics.eater},
        collect: ({localState}: Mechanic.context<bounds, cast>) => {...localState, walls: []},
      }),
    ],
  ),
]

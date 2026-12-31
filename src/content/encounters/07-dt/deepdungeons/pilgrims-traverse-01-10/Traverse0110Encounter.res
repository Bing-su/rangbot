open EncounterDefinition

type state = {shrubDirections: array<string>}
type context = Mechanic.context<state, CompassGeometry.point>

let source = "Ornamental Leafman"
let center: CompassGeometry.point = {x: -300.0, y: -300.0}
let hedgeMazing: calloutOptions = {severity: Info, durationMs: 13200.0}
let empty = () => {shrubDirections: []}
let rotate = TraverseFloor.rotate

let largeSafeSpot = directions =>
  directions
  ->Array.find(direction => directions->Array.includes(rotate(direction, 4.0)))
  ->Option.flatMap(axis => {
    let opposite = rotate(axis, 4.0)
    let clockwise = rotate(axis, 2.0)
    let counterclockwise = rotate(axis, -2.0)
    let third = directions->Array.find(direction => direction != axis && direction != opposite)
    switch third {
    | Some(third) if third != clockwise && third != counterclockwise =>
      // The larger safe sector is the midpoint of the semicircle without the third shrub.
      Some(third == rotate(axis, 1.0) || third == rotate(axis, 3.0) ? counterclockwise : clockwise)
    | _ => None
    }
  })

let hedgeWarning = ({event, localState}: context): Mechanic.decision<state> =>
  switch CompassGeometry.bearingRadians(center, event)->Option.map(TraverseFloor.octant) {
  | Some(direction)
    if localState.shrubDirections->Array.length < 3 &&
      !(localState.shrubDirections->Array.includes(direction)) =>
    let shrubDirections = localState.shrubDirections->Array.concat([direction])
    let next = {shrubDirections: shrubDirections}
    if shrubDirections->Array.length < 3 {
      {localState: next}
    } else {
      let alert = switch largeSafeSpot(shrubDirections) {
      | None => authoredAlert("avoidShrubs", ~options=hedgeMazing)
      | Some(safe) =>
        authoredAlert("hedgeSafe", ~options={...hedgeMazing, values: dict{"safe": safe}})
      }
      {localState: next, alerts: [alert]}
    }
  | _ => {}
  }

let encounter = TraverseFloor.restarting(
  ~id="dt-deep-dungeon-pilgrims-traverse-01-10",
  ~zoneId="501",
  [
    Mechanic.make(
      ~id="hedge-mazing",
      ~initial=empty,
      [
        Mechanic.castExtra({match: {id: One("AF37")}, postRun: hedgeWarning}),
        Mechanic.resetOnExecution({abilityId: One("AF36"), source}),
      ],
    ),
    onCast(
      "leafmash",
      {abilityId: One("AC17"), source},
      callout("awayFromJumps", ~options=info),
      ~delayMs=beforeCastEnds(5000.0),
    ),
  ],
)

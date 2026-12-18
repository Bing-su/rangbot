open EncounterDefinition

type state = {shrubDirections: array<string>}
type context = {event: CompassGeometry.point, state: state}

let source = "Ornamental Leafman"
let center: CompassGeometry.point = {x: -300.0, y: -300.0}
let hedgeMazing = {severity: Info, durationMs: 13200.0}
let initialState = () => {shrubDirections: []}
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

let hedgeWarning = ({event, state}: context): decision<state> =>
  switch CompassGeometry.bearingRadians(center, event)->Option.map(TraverseFloor.octant) {
  | Some(direction)
    if state.shrubDirections->Array.length < 3 &&
      !(state.shrubDirections->Array.includes(direction)) =>
    let shrubDirections = state.shrubDirections->Array.concat([direction])
    let next = {shrubDirections: shrubDirections}
    if shrubDirections->Array.length < 3 {
      {state: next}
    } else {
      let alert = switch largeSafeSpot(shrubDirections) {
      | None => authoredAlert("avoidShrubs", ~options=hedgeMazing)
      | Some(safe) =>
        authoredAlert("hedgeSafe", ~options={...hedgeMazing, values: dict{"safe": safe}})
      }
      {state: next, alerts: [alert]}
    }
  | _ => {}
  }

let encounter = TraverseFloor.restarting(
  ~id="dt-deep-dungeon-pilgrims-traverse-01-10",
  ~zoneId="501",
  ~initialState,
  [
    bindCastExtra({
      id: "hedge-mazing",
      eventKind: StartsUsingExtra,
      match: {id: One("AF37")},
      postRun: hedgeWarning,
    }),
    bindAbility({
      id: "hedge-cleanup",
      eventKind: ActionEffect,
      match: {abilityId: One("AF36"), source},
      updateState: _ => initialState(),
    }),
    bindAbility({
      id: "leafmash",
      eventKind: StartsUsing,
      match: {abilityId: One("AC17"), source},
      delayMs: Computed(ReactionTiming.beforeCastEnds(5000.0)),
      alert: authoredAlert("awayFromJumps", ~options={severity: Info}),
    }),
  ],
)

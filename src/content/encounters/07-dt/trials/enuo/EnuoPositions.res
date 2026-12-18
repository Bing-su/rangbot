open EncounterDefinition
module Geometry = EnuoGeometry

type portal = {sourceId: string, direction: Geometry.portal}
type state = {rotation: Geometry.rotation, portals: array<portal>, flareTargets: array<string>}
type stateContext = {state: state}
type observedPortal = {x: float, y: float, sourceId: string}
type portalContext = {state: state, event: observedPortal}
type ability = {abilityId: string}
type rotationContext = {state: state, event: ability}
type heading = {heading: float}
type gazeContext = {state: state, event: heading}

let initialState = () => {rotation: Geometry.Clockwise, portals: [], flareTargets: []}
let portalWarning: calloutOptions = {severity: Info, durationMs: 6000.0}

let portalAdvice = (first, second) => {
  let firstKey = Geometry.portalKey(first)
  switch second {
  | None =>
    if first == Geometry.Middle {
      authoredAlert("awayFromMiddle", ~options=portalWarning)
    } else {
      authoredAlert(
        "awayFromPortal",
        ~options={...portalWarning, values: dict{"direction": firstKey}},
      )
    }
  | Some(second) =>
    let secondKey = Geometry.portalKey(second)
    if first == Geometry.Middle && second == Geometry.Middle {
      authoredAlert("awayFromMiddleAndOut", ~options=portalWarning)
    } else if first == Geometry.Middle || second == Geometry.Middle {
      let direction = first == Geometry.Middle ? secondKey : firstKey
      authoredAlert(
        "awayFromPortalAndOut",
        ~options={...portalWarning, values: dict{"direction": direction}},
      )
    } else {
      let firstIndex = Geometry.directions8->Array.indexOf(firstKey)
      let secondIndex = Geometry.directions8->Array.indexOf(secondKey)
      if mod(firstIndex, 4) == mod(secondIndex, 4) {
        let values = dict{
          "first": Geometry.rotate8(firstKey, 2.0),
          "second": Geometry.rotate8(secondKey, 2.0),
        }
        authoredAlert("maxMeleeBetween", ~options={...portalWarning, values})
      } else {
        let edge = Geometry.rotate8(firstKey, 3.0) == secondKey ? secondKey : firstKey
        let direction = Geometry.rotate16(edge, 5.0)
        authoredAlert(
          "maxMeleeAt",
          ~options={...portalWarning, values: dict{"direction": direction}},
        )
      }
    }
  }
}

let collectPortal = ({state, event}: portalContext) => {
  let direction = Geometry.portalDirection({x: event.x, y: event.y})
  let alreadyObserved =
    state.portals->Array.some(portal =>
      portal.sourceId == event.sourceId && portal.direction == direction
    )
  if alreadyObserved {
    state
  } else {
    {...state, portals: state.portals->Array.concat([{sourceId: event.sourceId, direction}])}
  }
}

let announcePortals = ({state}: portalContext): decision<state> => {
  let next = {...state, portals: []}
  switch state.portals {
  | [first] => {state: next, alerts: [portalAdvice(first.direction, None)]}
  | [first, second] => {
      state: next,
      alerts: [portalAdvice(first.direction, Some(second.direction))],
    }
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let rules = [
  bindCastExtra({
    id: "naught-grows",
    eventKind: StartsUsingExtra,
    match: {id: Many(["C30D", "C30E"])},
    delayMs: Fixed(500.0),
    task: {key: _ => "portals", policy: KeepPending},
    updateState: collectPortal,
    postRun: announcePortals,
  }),
  bindAbility({
    id: "gaze-rotation",
    eventKind: StartsUsing,
    match: {abilityId: Many(["C31F", "C320"]), source: "Enuo"},
    updateState: ({state, event}: rotationContext) => {
      ...state,
      rotation: event.abilityId == "C31F" ? Clockwise : Counterclockwise,
    },
  }),
  bindCastExtra({
    id: "gaze-path",
    eventKind: StartsUsingExtra,
    match: {id: One("C321")},
    suppressMs: Fixed(30000.0),
    delayMs: Fixed(200.0),
    postRun: ({state, event}: gazeContext) => {
      let {first, last} = Geometry.gazePath(event.heading, state.rotation)
      {
        alerts: [
          authoredAlert(
            "gazePath",
            ~options={
              severity: Info,
              durationMs: 11300.0,
              values: dict{
                "first": first,
                "last": last,
                "rotation": Geometry.rotationKey(state.rotation),
              },
            },
          ),
        ],
      }
    },
  }),
]

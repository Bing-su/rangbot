open EncounterDefinition
module Compass = CompassGeometry

type ray = {abilityId: string, quadrant: string, endsAtMs: float}
type state = {
  hasSeenTopazStones: bool,
  stoneCount: int,
  acidicSlaver: bool,
  clusterRay: Null.t<ray>,
}
type rayEvent = {
  abilityId: string,
  castTimeMs: float,
  x: option<Compass.logCoordinate>,
  y: option<Compass.logCoordinate>,
}
type clusterContext = {state: state, event: rayEvent, nowMs: float}
type stateContext = {state: state}

let source = "Proto-Carbuncle"
let cast = castFrom(source)
let info = {severity: Info}
let initialState = () => {
  hasSeenTopazStones: false,
  stoneCount: 0,
  acidicSlaver: false,
  clusterRay: Null.null,
}

let rayQuadrant = (x, y) => {
  // Adjacent stones are 7.5 yalms from the arena center along one axis.
  let offsetX = Compass.round((x -. 100.0) /. 7.5)
  let offsetY = Compass.round((y -. 100.0) /. 7.5)
  switch (offsetX, offsetY) {
  | (0.0, 1.0) => Some("SW")
  | (1.0, 0.0) => Some("SE")
  | (0.0, -1.0) => Some("NE")
  | (-1.0, 0.0) => Some("NW")
  | _ => None
  }
}

let topazCluster = ({state, event, nowMs}: clusterContext): decision<state> =>
  switch (event.x->Compass.measured, event.y->Compass.measured) {
  | (Some(x), Some(y)) =>
    switch rayQuadrant(x, y) {
    | None => {}
    | Some(quadrant) =>
      let {abilityId, castTimeMs} = event
      switch state.clusterRay->Null.toOption {
      // The short and long rays start together. A resolved ray cannot belong to a new cast.
      | Some(prior) if prior.abilityId != abilityId && nowMs < prior.endsAtMs =>
        let firstRay = abilityId == "76E7" ? quadrant : prior.quadrant
        let lastRay = abilityId == "76EA" ? quadrant : prior.quadrant
        {
          state: {...state, clusterRay: Null.null},
          alerts: [
            authoredAlert(
              "topazCluster",
              ~options={
                ...info,
                durationMs: 7000.0,
                values: dict{"start": lastRay, "end": firstRay},
              },
            ),
          ],
        }
      | _ => {
          state: {
            ...state,
            clusterRay: Null.make({abilityId, quadrant, endsAtMs: nowMs +. castTimeMs}),
          },
        }
      }
    }
  | _ => {diagnostic: InsufficientEvidence}
  }

let topazStones = ({state}: stateContext): decision<state> => {
  let {hasSeenTopazStones, stoneCount, acidicSlaver} = state
  let next = {...state, hasSeenTopazStones: true}
  if !hasSeenTopazStones || stoneCount == 0 || (stoneCount == 2 && acidicSlaver) {
    {state: next}
  } else {
    let key = stoneCount < 4 ? "emptyTile" : "avoidPuddles"
    {state: next, alerts: [authoredAlert(key, ~options=info)]}
  }
}

let encounter = define({
  id: "ew-raid-p5n",
  zoneId: Zone("439"),
  initialState,
  triggers: [
    cast("searing-ray", One("76D7"), getBehind()),
    bindAbility({
      id: "searing-ray-reflected",
      eventKind: StartsUsing,
      match: {abilityId: One("76D8"), source},
      postRun: ({state}: stateContext) => {
        let key = state.acidicSlaver && state.stoneCount > 0 ? "goFrontAvoid" : "global.goFront"
        {alerts: [authoredAlert(key)]}
      },
    }),
    bindAbility({
      id: "ruby-glow",
      eventKind: StartsUsing,
      match: {abilityId: Many(["76D4", "76D5"]), source},
      suppressMs: Fixed(1000.0),
      response: aoe(),
    }),
    cast("crunch", Many(["76F0", "76F1"]), tankBuster({})),
    bindAbility({
      id: "count-topaz-stones",
      eventKind: StartsUsing,
      match: {abilityId: One("76DF"), source},
      updateState: ({state}: stateContext) => {...state, stoneCount: state.stoneCount + 1},
    }),
    bindAbility({
      id: "topaz-stones",
      eventKind: ActionEffect,
      match: {abilityId: One("76DE"), source, targetIndex: 0},
      postRun: topazStones,
    }),
    bindAbility({
      id: "clear-topaz-stones",
      eventKind: ActionEffect,
      match: {abilityId: One("76DE"), source, targetIndex: 0},
      delayMs: Fixed(9000.0),
      postRun: ({state}: stateContext) => {state: {...state, stoneCount: 0}},
    }),
    bindAbility({
      id: "topaz-cluster",
      eventKind: StartsUsing,
      match: {abilityId: Many(["76E7", "76EA"]), source},
      postRun: topazCluster,
    }),
    bindAbility({
      id: "clear-topaz-cluster",
      eventKind: ActionEffect,
      match: {abilityId: One("76E6"), source},
      updateState: ({state}: stateContext) => {...state, clusterRay: Null.null},
    }),
    cast("sonic-howl", One("76F2"), aoe()),
    bindAbility({
      id: "acidic-slaver",
      eventKind: StartsUsing,
      match: {abilityId: One("78EB"), source},
      updateState: ({state}: stateContext) => {...state, acidicSlaver: true},
    }),
    bindMarker({
      id: "venom-rain",
      eventKind: HeadMarker,
      match: {markerId: One("0178")},
      condition: isTarget,
      response: spread(),
    }),
    bindMarker({
      id: "venom-pool",
      eventKind: HeadMarker,
      match: {markerId: One("0064")},
      response: stack(),
    }),
    bindAbility({
      id: "starving-stampede",
      eventKind: StartsUsing,
      match: {abilityId: One("79E9"), source},
      delayMs: Fixed(2000.0),
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("starvingStampede", ~options={...info, durationMs: 5000.0}),
    }),
  ],
})

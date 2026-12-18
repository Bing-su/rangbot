open EncounterDefinition
open! DsrState

let order = phase =>
  switch phase {
  | Door => 1
  | Prison => 2
  | Thordan => 3
  | Nidhogg => 4
  | Rescue => 5
  | ThordanReturn => 6
  | Dragons => 7
  | DragonKing => 8
  }

let enter = (state: state, phase) => {
  ...initialState(),
  phase,
  markerOffset: state.markerOffset,
  knights: state.knights,
  dragon: state.dragon,
}

let advances = next => ({state}: context) => order(state.phase) < order(next)
let start = next => ({state}: context) => enter(state, next)

let castAndImpact = (id, source, abilityId, phase) => {
  let match: executionMatch = {abilityId: One(abilityId), source}
  [
    bindAbility({
      id,
      eventKind: StartsUsing,
      match: asCastMatch(match),
      // Only a new cast, not a late hit, can start the failed rescue branch.
      condition: ({state} as context: context) =>
        advances(phase)(context) || (state.phase == Rescue && phase == Thordan),
      updateState: start(phase),
    }),
    bindExecution({
      id: id ++ "-impact",
      eventKind: ActionExecution,
      match,
      condition: advances(phase),
      updateState: start(phase),
    }),
  ]
}

let starts =
  [
    castAndImpact("thordan-start", thordan, "63C8", Thordan),
    castAndImpact("nidhogg-start", nidhogg, "6708", Nidhogg),
    castAndImpact("thordan-return-start", thordan, "6B86", ThordanReturn),
  ]->Array.flat

let rules = starts->Array.concat([
  bindAbility({
    id: "door-brightwing-reset",
    eventKind: StartsUsing,
    match: {abilityId: One("62D4"), source: adelphel},
    condition: ({state}: context) => state.phase == Door,
    updateState: ({state}: context) => {...state, brightwing: 1},
  }),
  bindExecution({
    id: "dragons-start",
    eventKind: ActionExecution,
    match: {abilityId: One("6667"), source: thordan},
    condition: advances(Dragons),
    updateState: start(Dragons),
  }),
  bindExecutionSources({
    id: "dragon-king-start",
    eventKind: ActionExecution,
    match: {abilityId: One("71E4"), sources: Many([thordan, nidhogg])},
    condition: advances(DragonKing),
    updateState: start(DragonKing),
  }),
  bindExecution({
    id: "planar-prison",
    eventKind: ActionExecution,
    match: {abilityId: One("62E1"), source: grinnaux},
    updateState: ({state}: context) =>
      switch state.phase {
      | Nidhogg => enter(state, Rescue)
      | Door => {...state, brightwing: 1}
      | _ => state
      },
  }),
  bindAbility({
    id: "second-prison-spear",
    eventKind: StartsUsing,
    match: {abilityId: One("62E2"), source: "Ser Zephirin"},
    condition: ({state}: context) => state.phase == Nidhogg,
    updateState: ({state}: context) => enter(state, Rescue),
  }),
  bindExecution({
    id: "rescue-success",
    eventKind: ActionExecution,
    match: {abilityId: One("6317"), source: "Haurchefant"},
    condition: ({state}: context) => state.phase == Rescue,
    updateState: ({state}: context) => enter(state, ThordanReturn),
  }),
])

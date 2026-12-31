open EncounterDefinition
module Compass = CompassGeometry
type state = OrigenicsState.state
type stateContext = {state: state}
type cage = {y: option<Compass.logCoordinate>}
type cagesContext = {event: cage, state: state}

let ambrose = Many(["Ambrose the Undeparted", "Ambrose The Undeparted"])
let cageCast: abilitySourceMatch = {abilityId: One("8E4C"), sources: ambrose}
let cageLanes = ["north", "middle", "south"]
let cast = (id, ability, response) =>
  bindAbilitySources({
    id,
    eventKind: StartsUsing,
    match: {abilityId: One(ability), sources: ambrose},
    response,
  })

let collectCage = ({event, state}: cagesContext): option<decision<state>> =>
  switch event.y->Compass.measured {
  | Some(y) if state.blockedCages->Array.length < 2 =>
    let row = Math.round(y)
    let lane = row == 0.0 ? "middle" : row < 0.0 ? "north" : "south"
    if state.blockedCages->Array.includes(lane) {
      None
    } else {
      let blockedCages = state.blockedCages->Array.concat([lane])
      let next = {...state, blockedCages}
      switch cageLanes->Array.find(candidate => !Array.includes(blockedCages, candidate)) {
      | Some(safe) if blockedCages->Array.length == 2 =>
        let alert = state.sawCages
          ? authoredAlert(
              "cagesThenSpread",
              ~options={durationMs: 9000.0, values: dict{"safe": safe}},
            )
          : authoredAlert("lane." ++ safe, ~options={durationMs: 9000.0})
        Some({state: {...next, sawCages: true}, alerts: [alert]})
      | _ => Some({state: next})
      }
    }
  | _ => None
  }

let rooms = Many(["139C", "13A0", "13A2"])
let encounter = define({
  id: "dt-dungeon-origenics",
  zoneId: Zone("4B8"),
  initialState: OrigenicsState.initialState,
  triggers: [
    DungeonArena.opening(rooms, OrigenicsState.initialState),
    ...OrigenicsHerpekaris.rules(rooms),
    ...OrigenicsDeceiver.rules,
    cast("psychic-wave", "8E54", aoe()),
    cast("overwhelming-charge", "9941", getBehind()),
    cast("voltaic-slash", "8E55", tankBuster()),
    bindAbilitySourcesDecision({
      id: "psychokinesis-cages",
      eventKind: StartsUsing,
      match: cageCast,
      postRun: collectCage,
    }),
    bindExecutionSources({
      id: "cages-resolved",
      eventKind: ActionExecution,
      match: cageCast,
      updateState: ({state}: stateContext) => {...state, blockedCages: [], sawCages: true},
    }),
    bindAbilitySources({
      id: "extrasensory-field",
      eventKind: StartsUsing,
      match: {abilityId: One("8E50"), sources: ambrose},
      alert: authoredAlert("knockbackNorthSouth", ~options=info),
    }),
    bindAbilitySources({
      id: "psychokinetic-charge",
      eventKind: StartsUsing,
      match: {abilityId: One("988F"), sources: ambrose},
      postRun: ({state}: stateContext) => {
        let key = state.sawCharge ? "knockbackBehindThenSpread" : "knockbackBehind"
        {state: {...state, sawCharge: true}, alerts: [authoredAlert(key, ~options=info)]}
      },
    }),
    bindExecutionSources({
      id: "electrolance",
      eventKind: ActionExecution,
      match: {abilityId: One("8E4D"), sources: ambrose},
      task: {cancelOn: DungeonArena.cancelOnOpening},
      delayMs: Fixed(5000.0),
      alert: authoredAlert("avoidZigzag", ~options={...info, durationMs: 8000.0}),
    }),
    onActionExecution(
      "electrolance-assimilation",
      {abilityId: One("982A"), source: "Electrolance"},
      callout("global.sides"),
      ~task={cancelOn: DungeonArena.cancelOnOpening},
      ~delayMs=4500.0,
      ~suppressMs=10000.0,
    ),
  ],
})

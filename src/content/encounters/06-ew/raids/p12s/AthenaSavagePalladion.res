open EncounterDefinition
module Fight = AthenaSavageState
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
type memory = {...MemoryFields.event, id: string}
type memoryContext = {state: state, event: memory, world: Fight.world}
external memoryFields: memory => MemoryFields.event = "%identity"
let direction8 = CompassGeometry.direction8
let isCardinal = CompassGeometry.isCardinal

let athena = Fight.athena
let anthropos = "Anthropos"
let center: Compass.point = {x: 100.0, y: 100.0}
let numbers = Map.fromArray([
  (0x0150, 1),
  (0x0151, 2),
  (0x0152, 3),
  (0x0153, 4),
  (0x01b5, 5),
  (0x01b6, 6),
  (0x01b7, 7),
  (0x01b8, 8),
])
let baitPairs = [(5, 7), (6, 8), (1, 3), (2, 4)]

let flameDelay = (palladion: Fight.palladion, round) => {
  if palladion.order->Array.length != 8 {
    1
  } else {
    let intercardinals =
      palladion.order
      ->Array.mapWithIndex((id, index) =>
        palladion.candidates
        ->Dict.get(id)
        ->Option.flatMap(direction => isCardinal(direction) ? None : Some(index + 1))
      )
      ->Array.filterMap(value => value)
    let previous = round == 0 ? Some(0) : intercardinals->Array.get(round - 1)
    switch (intercardinals->Array.get(round), previous) {
    | (Some(next), Some(previous)) => next - previous
    | _ => 1
    }
  }
}

let flameCue = (palladion: Fight.palladion, phase) =>
  switch baitPairs->Array.get(phase) {
  | None => []
  | Some((first, second)) =>
    let delay = flameDelay(palladion, phase)
    let durationMs = (phase == 0 ? 5500.0 : 2500.0) +. 3000.0 *. Int.toFloat(delay - 1)
    let info = authoredAlert("whiteFlameGroup", ~options={severity: Info, durationMs})->withValues(
      dict{
        "first": Numeric(Int.toFloat(first)),
        "second": Numeric(Int.toFloat(second)),
        "delay": Numeric(Int.toFloat(delay)),
      },
    )
    let number = palladion.number->Null.toOption
    if number == Some(first) || number == Some(second) {
      [
        authoredAlert("whiteFlamePersonal", ~options={durationMs: durationMs})->withValues(
          dict{"delay": Numeric(Int.toFloat(delay))},
        ),
        info,
      ]
    } else {
      [info]
    }
  }

let warnNumber = ({state, event}: context): decision<state> =>
  switch Fight.markerId(state, event.markerId)->Option.flatMap(marker =>
    marker->Float.isFinite ? numbers->Map.get(Float.toInt(marker)) : None
  ) {
  | Some(number) => {
      state: {...state, palladion: {...state.palladion, number: Null.make(number)}},
      alerts: [
        authoredAlert("limitCut", ~options={durationMs: 20000.0})->withValues(
          dict{"number": Numeric(Int.toFloat(number))},
        ),
      ],
    }
  | None => {}
  }

let rememberClone = ({state, event, world}: context) =>
  switch (world.actor(Some(event.id)).id, Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(id), Some(x), Some(y))
    if Math.abs(Compass.hypot(x -. 100.0, y -. 100.0) -. 10.0) < 0.25 =>
    switch Compass.bearingRadians(center, {x, y}) {
    | Some(bearing) =>
      let candidates = Dict.copy(state.palladion.candidates)
      candidates->Dict.set(id, direction8(bearing))
      {...state, palladion: {...state.palladion, candidates}}
    | None => state
    }
  | _ => state
  }
let waitingForJumps = ({state}: context) => !state.palladion.jumps
let startJumps = ({state}: context) => {...state, palladion: {...state.palladion, jumps: true}}
let readyModel = ({state, event}: memoryContext) =>
  state.palladion.jumps &&
  state.palladion.order->Array.length < 8 &&
  MemoryFields.memoryNumber(memoryFields(event), "ModelStatus") == Some(16384.0)

let recordModel = ({state, event, world}: memoryContext) => {
  let palladion = state.palladion
  switch world.actor(Some(event.id)).id {
  | Some(id)
    if palladion.candidates->Dict.get(id)->Option.isSome &&
      !(palladion.order->Array.includes(id)) => {
      ...state,
      palladion: {...palladion, order: palladion.order->Array.concat([id])},
    }
  | _ => state
  }
}

let firstFlame = ({state}: context): decision<state> => {alerts: flameCue(state.palladion, 0)}
let inPalladion = ({state}: context) =>
  Fight.inPhase(state, "palladion") && state.palladion.hits < 3

let nextFlame = ({state}: context): decision<state> => {
  let hits = state.palladion.hits + 1
  {
    state: {...state, palladion: {...state.palladion, hits}},
    alerts: flameCue(state.palladion, hits),
  }
}

let rules = [
  bindMarkerObserver({
    id: "palladion-number",
    eventKind: HeadMarker,
    condition: Fight.personal,
    postRun: warnNumber,
  }),
  bindCombatant({
    id: "palladion-clone",
    eventKind: AddedCombatant,
    match: {npcNameId: One("12378")},
    updateState: rememberClone,
  }),
  bindAbility({
    id: "palladion-jumps",
    eventKind: ActionEffect,
    match: {abilityId: One("82F3"), source: athena},
    condition: waitingForJumps,
    updateState: startJumps,
  }),
  bindMemoryObserver({
    id: "palladion-model-status",
    eventKind: CombatantMemory,
    condition: readyModel,
    updateState: recordModel,
  }),
  bindAbility({
    id: "palladion-initial-flame",
    eventKind: StartsUsing,
    match: {abilityId: One("82F5"), source: athena},
    delayMs: Fixed(2000.0),
    task: {policy: KeepPending, cancelOn: {triggerId: One("athena-phase")}},
    postRun: firstFlame,
  }),
  bindExecution({
    id: "palladion-follow-up-flame",
    eventKind: ActionExecution,
    match: {abilityId: One("82EF"), source: anthropos},
    condition: inPalladion,
    postRun: nextFlame,
  }),
]

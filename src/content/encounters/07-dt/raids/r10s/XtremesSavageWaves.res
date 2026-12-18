open EncounterDefinition
module Fight = XtremesSavageState
module Wave = XtremesWave
type state = Fight.state
type context = Fight.context

let rotate8 = CompassGeometry.rotate8

let observedDirection = ({event, world}: context) => {
  let actor = world.actorPosition(event.targetId, {maxAgeMs: 30000.0})
  if ActorPositionEvidence.kind(actor) == "available" {
    let position = ActorPositionEvidence.observation(actor).event
    Wave.waveDirection(position.x, position.y)
  } else {
    None
  }
}

let waveEnd_updateState = ({state}: context) => {...state, waveDirection: "unknown"}
let waveDirection_postRun = (context: context): decision<state> => {
  let state = context.state
  switch observedDirection(context) {
  | None => {state: {...state, waveDirection: "unknown"}, diagnostic: InsufficientEvidence}
  | Some(direction) => {state: {...state, waveDirection: Wave.cardinalKey(direction)}}
  }
}
let snakingWaveCone_condition = ({state}: context) => state.phase == Snaking
let snakingWaveCone_postRun = (context: context): decision<state> =>
  switch observedDirection(context) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(direction) =>
    let wave = Wave.cardinalKey(direction)
    let values = dict{"wave": wave, "cone": rotate8(wave, 4.0)}
    {alerts: [authoredAlert("waveCone", ~options={severity: Info, durationMs: 10200.0, values})]}
  }

let sickSwell_postRun = ({event, state}: context): decision<state> => {
  let direction =
    Wave.directions->Array.find(direction => Wave.cardinalKey(direction) == state.waveDirection)
  switch direction {
  | None => {alerts: [authoredAlert("swellUnknown")], diagnostic: InsufficientEvidence}
  | Some(direction) =>
    let avoid = Wave.swellAvoid(direction, event.x, event.y)->Wave.avoidanceKey
    let values = dict{"wave": state.waveDirection, "avoid": avoid}
    {alerts: [authoredAlert("sickSwell", ~options={values: values})]}
  }
}

let rules = [
  bindAbility({
    id: "wave-end",
    eventKind: ActionEffect,
    match: {abilityId: One("B5CE"), source: "Deep Blue"},
    updateState: waveEnd_updateState,
  }),
  bindTether({
    id: "wave-direction",
    eventKind: Tether,
    match: {source: "Deep Blue", id: One("0174")},
    delayMs: Fixed(100.0),
    task: {cancelOn: {triggerId: One("wave-end")}},
    postRun: waveDirection_postRun,
  }),
  bindTether({
    id: "snaking-wave-cone",
    eventKind: Tether,
    match: {source: "Deep Blue", id: One("0174")},
    condition: snakingWaveCone_condition,
    delayMs: Fixed(100.0),
    suppressMs: Fixed(9999000.0),
    task: {cancelOn: {triggerId: One("wave-end")}},
    postRun: snakingWaveCone_postRun,
  }),
  bindCastExtra({
    id: "sick-swell",
    eventKind: StartsUsingExtra,
    match: {id: One("B5CE")},
    delayMs: Fixed(1000.0),
    task: {cancelOn: {triggerId: One("wave-end")}},
    postRun: sickSwell_postRun,
  }),
]

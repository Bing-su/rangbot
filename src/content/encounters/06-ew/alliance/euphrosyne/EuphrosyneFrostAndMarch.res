open EncounterDefinition
module Data = EuphrosyneState

type state = Data.state
type actualCast = {target: string}
type rondelContext = {state: state, event: actualCast, nowMs: float}
type executionContext = {state: state, event: ActionExecutions.fields}
let nophica = "Nophica"
let halone = "Halone"
let menphina = "Menphina"
let marchDirections = matchEffects([
  ("DD2", "Front"),
  ("DD3", "Back"),
  ("DD4", "Left"),
  ("DD5", "Right"),
])
let tetraMove = matchAbility([("7D46", "Out"), ("7D47", "In"), ("7D48", "Left"), ("7D49", "Right")])
let tetraImpact = matchAbility([
  ("7D4A", "In"),
  ("7D4B", "Out"),
  ("7D4C", "Left"),
  ("7D4D", "Right"),
])
let landMove = matchAbility([("801A", "Out"), ("8018", "In")])
let safeEnd = matchAbility([
  ("7BD7", "Back"),
  ("7BD8", "Back"),
  ("7BD9", "Front"),
  ("7BDA", "Front"),
])
let safeSide = matchAbility([("7BE0", "Left"), ("7BE1", "Right")])

let givingLand = ({state, event, nowMs}: Data.abilityContext): decision<state> => {
  let move = landMove.require(event.abilityId)
  let message = switch state.march->Null.toOption {
  | Some(march) if march.endsMs > nowMs && march.endsMs -. nowMs <= 10000.0 =>
    "march" ++ march.direction ++ move
  | _ => "global.get" ++ move
  }
  {alerts: [authoredAlert(message)]}
}

let nophicaMechanics = [
  bindEffect({
    id: "floral-haze",
    eventKind: GainsEffect,
    match: {effectId: Many(marchDirections.keys)},
    condition: Data.onEffectTarget,
    updateState: ({state, event, nowMs}: Data.effectContext) =>
      switch marchDirections.get(event.effectId) {
      | None => state
      | Some(direction) =>
        let march: Data.march = {id: event.effectId, direction, endsMs: nowMs +. event.durationMs}
        {...state, march: Null.make(march)}
      },
  }),
  bindEffect({
    id: "floral-haze-cleared",
    eventKind: LosesEffect,
    match: {effectId: Many(marchDirections.keys)},
    condition: Data.onEffectTarget,
    updateState: ({state, event}: Data.effectContext) =>
      state.march->Null.mapOr(false, march => march.id == event.effectId)
        ? {...state, march: Null.null}
        : state,
  }),
  bindAbility({
    id: "giving-land",
    eventKind: StartsUsing,
    match: {abilityId: Many(landMove.keys), source: nophica},
    postRun: givingLand,
  }),
]

let tetraPreview = ({state, event}: Data.abilityContext): decision<state> =>
  switch tetraMove.get(event.abilityId) {
  | None => {}
  | Some(_) if state.tetraResolved => {}
  | Some(move) =>
    let tetra = state.tetra->Array.concat([move])
    let route = switch tetra->Array.slice(~start=0, ~end=4) {
    | [first, second, third, fourth] =>
      let values = dict{"first": first, "second": second, "third": third, "fourth": fourth}
      Some(silentAlert("tetraRoute", {durationMs: 7500.0, values}))
    | _ => None
    }
    let alerts = switch route {
    | Some(alert) => [alert]
    | None if tetra->Array.length == 1 => [
        authoredAlert("tetra." ++ move, ~options={...info, durationMs: 7000.0}),
      ]
    | _ => []
    }
    {state: {...state, tetra, tetraResolved: Option.isSome(route)}, alerts}
  }

let tetraFollowup = ({state, event}: executionContext): decision<state> => {
  let index =
    tetraImpact.get(event.abilityId)->Option.mapOr(-1, resolved =>
      state.tetra->Array.indexOf(resolved)
    )
  if index < 0 {
    {}
  } else {
    let tetra = state.tetra->Array.slice(~start=index + 1)
    let alerts =
      tetra
      ->Array.get(0)
      ->Option.mapOr([], move => [
        authoredAlert("tetra." ++ move, ~options={...info, durationMs: 1500.0}),
      ])
    {state: {...state, tetra}, alerts}
  }
}

let iceRondel = ({state, nowMs}: rondelContext) => nowMs >= state.iceDartUntil

let haloneMechanics = [
  bindAbility({
    id: "tetrapagos-reset",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7D45", "7D59"]), source: halone},
    updateState: ({state}: Data.stateContext) => {
      ...state,
      tetra: [],
      tetraResolved: false,
    },
  }),
  bindAbility({
    id: "tetrapagos-preview",
    eventKind: StartsUsing,
    match: {abilityId: Many(tetraMove.keys), source: halone},
    postRun: tetraPreview,
  }),
  bindExecution({
    id: "tetrapagos-followup",
    eventKind: ActionExecution,
    match: {abilityId: Many(tetraImpact.keys), source: halone},
    condition: ({state}: executionContext) => state.tetraResolved,
    postRun: tetraFollowup,
  }),
  bindAbility({
    id: "ice-dart",
    eventKind: StartsUsing,
    match: {abilityId: One("7D66"), source: halone},
    condition: ({event, world}: Data.personal) => isTarget({event, world}),
    updateState: ({state, nowMs}: Data.personal) => {...state, iceDartUntil: nowMs +. 10000.0},
    alert: authoredAlert("global.spread"),
  }),
  bindAbility({
    id: "ice-rondel",
    eventKind: StartsUsing,
    match: {abilityId: One("7D67"), source: halone},
    condition: iceRondel,
    delayMs: Fixed(500.0),
    guard: iceRondel,
    postRun: ({event}: rondelContext) => {
      let alert =
        event.target == ""
          ? authoredAlert("global.stackMarker")
          : authoredAlert("global.stackOnPlayer", ~options={values: dict{"player": event.target}})
      {alerts: [alert]}
    },
  }),
]

let attachedFrost = ({state, event, nowMs}: Data.abilityContext): decision<state> =>
  switch state.claw->Null.toOption {
  | Some(claw) if nowMs -. claw.atMs < 10000.0 =>
    let message = "frost" ++ safeEnd.require(event.abilityId) ++ claw.safeSide
    {state: {...state, claw: Null.null}, alerts: [authoredAlert(message)]}
  | _ => {diagnostic: InsufficientEvidence}
  }

let menphinaMechanics = [
  bindAbility({
    id: "waxing-claw",
    eventKind: StartsUsing,
    match: {abilityId: Many(safeSide.keys), source: menphina},
    updateState: ({state, event, nowMs}: Data.abilityContext) => {
      let safeSide = safeSide.require(event.abilityId)
      {...state, claw: Null.make({Data.safeSide, atMs: nowMs})}
    },
  }),
  bindAbility({
    id: "attached-midnight-frost",
    eventKind: StartsUsing,
    match: {abilityId: Many(safeEnd.keys), source: menphina},
    delayMs: Fixed(300.0),
    postRun: attachedFrost,
  }),
]

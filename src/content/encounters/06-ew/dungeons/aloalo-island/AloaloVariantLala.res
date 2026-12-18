open EncounterDefinition
open AloaloVariantState

type marker = {markerId: string, targetId: string}
type markerContext = {state: state, event: marker, world: targetWorld}
type ability = {abilityId: string}
type abilityContext = {state: state, event: ability}
type effect = {effectId: string, targetId: string}
type effectContext = {state: state, event: effect, world: targetWorld}
type stateContext = {state: state}

let source = "Lala"
let cast = castFrom(source)
let blightCasts = matchAbility([
  ("886F", ToRight),
  ("8870", ToLeft),
  ("8871", Back),
  ("8872", Front),
])
let analysisEffects = matchEffects([
  ("E8E", Front),
  ("E8F", Back),
  ("E90", ToRight),
  ("E91", ToLeft),
])
let marchEffects = matchEffects([("E83", Front), ("E84", Back), ("E85", ToLeft), ("E86", ToRight)])
let info = {severity: Info}

let rotate = (direction, turn) =>
  switch (direction, turn->Null.toOption) {
  | (direction, None) => direction
  | (Front, Some(Clockwise)) | (Back, Some(Counterclockwise)) => ToRight
  | (ToRight, Some(Clockwise)) | (ToLeft, Some(Counterclockwise)) => Back
  | (Back, Some(Clockwise)) | (Front, Some(Counterclockwise)) => ToLeft
  | (ToLeft, Some(Clockwise)) | (ToRight, Some(Counterclockwise)) => Front
  }

let onPlayer = ({event, world}: effectContext) =>
  isTarget({event: {targetId: event.targetId}, world})

let warnMovement = (
  effects: matchTable<direction>,
  prefix,
  durationMs,
  {state, event}: effectContext,
): decision<state> =>
  switch effects.get(event.effectId) {
  | None => {}
  | Some(direction) =>
    let direction = rotate(direction, state.playerTurn)->directionKey
    {
      state: {...state, playerTurn: Null.null},
      alerts: [authoredAlert(prefix ++ direction, ~options={durationMs: durationMs})],
    }
  }

let rules = [
  bindMarker({
    id: "lala-rotation",
    eventKind: HeadMarker,
    match: {markerId: Many(["01E4", "01E5"]), target: source},
    updateState: ({state, event}: markerContext) => {
      ...state,
      bossTurn: Null.make(event.markerId == "01E4" ? Clockwise : Counterclockwise),
    },
  }),
  bindMarker({
    id: "player-rotation",
    eventKind: HeadMarker,
    match: {markerId: Many(["01ED", "01EE"])},
    condition: ({event, world}: markerContext) =>
      isTarget({event: {targetId: event.targetId}, world}),
    updateState: ({state, event}: markerContext) => {
      ...state,
      playerTurn: Null.make(event.markerId == "01ED" ? Clockwise : Counterclockwise),
    },
  }),
  cast("inferno-theorem", One("887F"), aoe()),
  bindAbility({
    id: "arcane-blight-open",
    eventKind: StartsUsing,
    match: {abilityId: Many(blightCasts.keys), source},
    updateState: ({state, event}: abilityContext) => {
      ...state,
      blightSafe: blightCasts.get(event.abilityId)->Null.fromOption,
    },
  }),
  bindAbility({
    id: "arcane-blight",
    eventKind: StartsUsing,
    match: {abilityId: One("8873"), source},
    delayMs: Fixed(1000.0),
    postRun: ({state}: stateContext) => {
      let alert = switch state.blightSafe->Null.toOption {
      | None => authoredAlert("safeZone")
      | Some(safe) =>
        let direction = rotate(safe, state.bossTurn)->directionKey
        authoredAlert("blightDirection", ~options={values: dict{"direction": direction}})
      }
      {state: {...state, blightSafe: Null.null, bossTurn: Null.null}, alerts: [alert]}
    },
  }),
  bindEffect({
    id: "analysis",
    eventKind: GainsEffect,
    match: {effectId: Many(analysisEffects.keys), source},
    condition: onPlayer,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(12000.0),
    postRun: warnMovement(analysisEffects, "faceLala.", 8000.0, _),
  }),
  cast("floral-figure", One("8880"), callout("seedsDonuts", ~options=info)),
  cast("faunal-figure", One("8882"), callout("armadilloAoes", ~options=info)),
  cast("constructive-figure", One("8884"), callout("treeLines", ~options=info)),
  cast("strategic-strike", One("887E"), tankBuster({})),
  bindEffect({
    id: "calculated-trajectory",
    eventKind: GainsEffect,
    match: {effectId: Many(marchEffects.keys)},
    condition: onPlayer,
    delayMs: Fixed(3000.0),
    postRun: warnMovement(marchEffects, "march.", 7000.0, _),
  }),
]

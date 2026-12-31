open EncounterDefinition
open AloaloVariantState

type marker = {markerId: string, targetId: string}
type markerContext = {state: state, event: marker, world: targetWorld}
type effect = {effectId: string, targetId: string}
type effectContext = {state: state, event: effect, world: targetWorld}
type stateContext = {state: state}

let boss = enemy("Lala")
let bossTurns = matchMarkers([("01E4", Clockwise), ("01E5", Counterclockwise)])
let playerTurns = matchMarkers([("01ED", Clockwise), ("01EE", Counterclockwise)])
let openings = boss.casts([("886F", ToRight), ("8870", ToLeft), ("8871", Back), ("8872", Front)])
let analysisEffects = matchEffects([
  ("E8E", Front),
  ("E8F", Back),
  ("E90", ToRight),
  ("E91", ToLeft),
])
let marchEffects = matchEffects([("E83", Front), ("E84", Back), ("E85", ToLeft), ("E86", ToRight)])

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

let resolveBlight = ({state}: stateContext) => {
  let next = {...state, blightSafe: Null.null, bossTurn: Null.null}
  switch state.blightSafe->Null.toOption {
  | None => announce("safeZone", ~state=next)
  | Some(safe) =>
    let direction = rotate(safe, state.bossTurn)->directionKey
    announce("blightDirection", ~state=next, ~options={values: dict{"direction": direction}})
  }
}

let rules = [
  bindMarker({
    id: "lala-rotation",
    eventKind: HeadMarker,
    match: {markerId: Many(bossTurns.keys), target: boss.name},
    updateState: ({state, event}: markerContext) => {
      ...state,
      bossTurn: Null.make(bossTurns.require(event.markerId)),
    },
  }),
  bindMarker({
    id: "player-rotation",
    eventKind: HeadMarker,
    match: {markerId: Many(playerTurns.keys)},
    condition: ({event, world}: markerContext) =>
      isTarget({event: {targetId: event.targetId}, world}),
    updateState: ({state, event}: markerContext) => {
      ...state,
      playerTurn: Null.make(playerTurns.require(event.markerId)),
    },
  }),
  boss.cast("inferno-theorem", ["887F"], aoe()),
  openings.on(
    "arcane-blight-open",
    Collect((state: state, safe) => {...state, blightSafe: Null.make(safe)}),
  ),
  boss.decideCast("arcane-blight", ["8873"], resolveBlight, ~at=AfterStart(1000.0)),
  bindEffect({
    id: "analysis",
    eventKind: GainsEffect,
    match: {effectId: Many(analysisEffects.keys), source: boss.name},
    condition: onPlayer,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(12000.0),
    postRun: warnMovement(analysisEffects, "faceLala.", 8000.0, _),
  }),
  boss.cast("floral-figure", ["8880"], callout("seedsDonuts", ~options=info)),
  boss.cast("faunal-figure", ["8882"], callout("armadilloAoes", ~options=info)),
  boss.cast("constructive-figure", ["8884"], callout("treeLines", ~options=info)),
  boss.cast("strategic-strike", ["887E"], tankBuster()),
  bindEffect({
    id: "calculated-trajectory",
    eventKind: GainsEffect,
    match: {effectId: Many(marchEffects.keys)},
    condition: onPlayer,
    delayMs: Fixed(3000.0),
    postRun: warnMovement(marchEffects, "march.", 7000.0, _),
  }),
]

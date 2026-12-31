open EncounterDefinition

type state = {firstTarget: Null.t<string>}
type player = {matches: string => bool}
type world = {player: player}
type context = {state: state, event: targetEvent, world: world}

let initialState = () => {firstTarget: Null.null}
let resetOn = [actorControlReset(One("4000000F"))]

let deepCutMarker = "01D7"

let collect = (first, targetId, matches) =>
  switch first->Null.toOption {
  | None => (Null.make(targetId), [])
  | Some(firstTarget) =>
    let targeted = matches(firstTarget) || matches(targetId)
    let message = targeted ? "global.tankCleaveOnYou" : "global.avoidTankCleave"
    (Null.null, [authoredAlert(message, ~options=info)])
  }

let marker = (id, markerId) =>
  bindMarker({
    id,
    eventKind: HeadMarker,
    match: {markerId: One(markerId)},
    postRun: ({state, event, world}: context) => {
      let (firstTarget, alerts) = collect(state.firstTarget, event.targetId, world.player.matches)
      {state: {firstTarget: firstTarget}, alerts}
    },
  })

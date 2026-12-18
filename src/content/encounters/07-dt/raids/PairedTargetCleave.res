open EncounterDefinition

type state = {firstTarget: Null.t<string>}
type player = {matches: string => bool}
type world = {player: player}
type context = {state: state, event: targetEvent, world: world}

let initialState = () => {firstTarget: Null.null}
let resetOn = [actorControlReset(One("4000000F"))]

let marker = (id, markerId) =>
  bindMarker({
    id,
    eventKind: HeadMarker,
    match: {markerId: One(markerId)},
    postRun: ({state, event, world}: context) =>
      switch state.firstTarget->Null.toOption {
      | None => {state: {firstTarget: Null.make(event.targetId)}}
      | Some(firstTarget) =>
        let targeted = world.player.matches(firstTarget) || world.player.matches(event.targetId)
        let message = targeted ? "global.tankCleaveOnYou" : "global.avoidTankCleave"
        {state: initialState(), alerts: [authoredAlert(message, ~options={severity: Info})]}
      },
  })

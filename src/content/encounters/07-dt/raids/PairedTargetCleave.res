open EncounterDefinition

type pair = {firstTarget: Null.t<string>}
let empty = () => {firstTarget: Null.null}
let resetOn = [actorControlReset(One("4000000F"))]

let resolve = ({localState, event, world}: Mechanic.context<pair, targetEvent>): Mechanic.decision<
  pair,
> =>
  switch localState.firstTarget->Null.toOption {
  | None => {localState: {firstTarget: Null.make(event.targetId)}}
  | Some(firstTarget) =>
    let targeted =
      world.player.matches(Some(firstTarget)) || world.player.matches(Some(event.targetId))
    let message = targeted ? "global.tankCleaveOnYou" : "global.avoidTankCleave"
    {localState: empty(), alerts: [authoredAlert(message, ~options=info)]}
  }

let marker = (id, markerId) =>
  Mechanic.make(
    ~id,
    ~initial=empty,
    [
      Mechanic.marker({
        match: {markerId: One(markerId)},
        postRun: resolve,
      }),
    ],
  )

let deepCut = marker("deep-cut", "01D7")

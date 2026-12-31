open EncounterDefinition

let restarting = (~id, ~zoneId, ~initialState=?, triggers) =>
  define({
    id,
    zoneId: Zone(zoneId),
    ?initialState,
    resetOn: [actorControlReset(One("4000000F"))],
    triggers,
  })

let directions8 = CompassGeometry.directions8
let octant = bearing => CompassGeometry.selectDirection(directions8, bearing)
let rotate = (direction, steps) => CompassGeometry.rotateDirection(directions8, direction, steps)

type targetedCast = {targetId: string, target: string}
type targetedContext = {event: targetedCast, world: targetWorld}
let targetedNotice = (key, severity, {event, world}: targetedContext): decision<'state> => {
  let alert = if isTarget({event: {targetId: event.targetId}, world}) {
    authoredAlert(key ++ "OnYou", ~options={severity: severity})
  } else if event.target == "" {
    authoredAlert(key, ~options={severity: severity})
  } else {
    authoredAlert(key ++ "OnPlayer", ~options={severity, values: dict{"player": event.target}})
  }
  {alerts: [alert]}
}

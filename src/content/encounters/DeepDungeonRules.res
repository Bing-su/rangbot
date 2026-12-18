open EncounterDefinition

type logMessage = {id: string, param1: string}
type messageContext = {event: logMessage}
type player = {hasCapability: string => bool}
type world = {player: player}
type castContext = {world: world}

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let mimicSpawn = npcNameId =>
  bindCombatant({
    id: "mimic-spawn",
    eventKind: AddedCombatant,
    match: {npcNameId: npcNameId},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("mimicSpawned", ~options={severity: Info}),
  })

let hasSilence = ({world}: castContext) => world.player.hasCapability("silence")

let mimicInterrupt = (id, abilityId) =>
  onCast(
    id,
    {abilityId: One(abilityId), source: "Mimic"},
    callout("interruptMimic"),
    ~options={condition: hasSilence},
  )

let duplicateItem = (id, logIds, lookup) =>
  bindSystemLog({
    id,
    eventKind: SystemLogMessage,
    match: {id: logIds},
    postRun: ({event}: messageContext) => {
      let item = lookup(event.id, parseInt(event.param1, 16))->Option.getOr("unknown")
      {
        alerts: [
          authoredAlert("duplicateItem", ~options={severity: Info, values: dict{"item": item}}),
        ],
      }
    },
  })

let passage = bindSystemLog({
  id: "pylon-of-passage",
  eventKind: SystemLogMessage,
  match: {id: One("1C4D")},
  alert: authoredAlert("pylonActive", ~options={severity: Info}),
})

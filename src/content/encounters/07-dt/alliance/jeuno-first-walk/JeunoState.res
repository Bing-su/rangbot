open EncounterDefinition

type cleave = {targets: array<string>, pending: bool}
let emptyCleave = {targets: [], pending: false}

type breath = {key: string, direction: Null.t<string>}
type state = {
  breath: Null.t<breath>,
  spike: cleave,
  splitter: cleave,
  rage: cleave,
  burningBattlements: bool,
  burningKeep: bool,
  pastFirstNebula: bool,
}

let initialState = () => {
  breath: Null.null,
  spike: emptyCleave,
  splitter: emptyCleave,
  rage: emptyCleave,
  burningBattlements: false,
  burningKeep: false,
  pastFirstNebula: false,
}

type stateContext = {state: state}
type player = {matches: string => bool, hasCapability: string => bool}
type world = {player: player}
type playerContext = {state: state, world: world}
type cast = {abilityId: string, castTimeMs: float, source: string, sourceId: string}
type castContext = {event: cast, world: world}
type targetMarkerContext = {state: state, event: targetEvent}

let infoFor = (durationMs): calloutOptions => {severity: Info, durationMs}
let alertFor = (durationMs): calloutOptions => {severity: Alert, durationMs}
let alarmFor = (durationMs): calloutOptions => {severity: Alarm, durationMs}

let sourceName = ({event}: castContext) => dict{"name": event.source}
let otherCaster = ({event, world}: castContext) => !world.player.matches(event.sourceId)
let canInterrupt = ({world}: castContext) => world.player.hasCapability("silence")

open EncounterDefinition

type state = {
  dragonBreathDirection: Null.t<string>,
  spikeTargets: array<string>,
  splitterTargets: array<string>,
  rageTargets: array<string>,
  burningBattlements: bool,
  burningKeep: bool,
  pastFirstNebula: bool,
}

let initialState = () => {
  dragonBreathDirection: Null.null,
  spikeTargets: [],
  splitterTargets: [],
  rageTargets: [],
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

let cleaveWarning = (world: world, targets, avoidKey, durationMs) => {
  let key =
    targets->Array.some(id => world.player.matches(id)) ? "global.tankCleaveOnYou" : avoidKey
  authoredAlert(key, ~options=alertFor(durationMs))
}

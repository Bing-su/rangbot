open EncounterDefinition

let resets = [combatReset(Changed), actorControlReset(Many(["4000000F", "40000010"]))]

let restarting = (~id, ~zoneId, ~initialState=?, triggers) =>
  define({id, zoneId: Zone(zoneId), resetOn: resets, ?initialState, triggers})

type effectReference = {targetId: string, sourceId: string, effectId: string}
type statusObservation = {applicationSequence: float}
type status = {kind: string, observation: option<statusObservation>}
type actor = {id: option<string>, matches: string => bool, matchesOptional: option<string> => bool}
type player = ActorView.t
type world = {
  actor: string => actor,
  player: player,
  statusEffect: (effectReference, option<float>) => status,
}
type context<'state, 'event> = {state: 'state, event: 'event, world: world, nowMs: float}

let isActive = (world: world, effect, application) =>
  world.statusEffect(effect, application).kind == "active"

type target = {target: string}
type retaliationContext = {event: target}
let retaliation = (id, effectId, target) =>
  bindEffect({
    id,
    eventKind: GainsEffect,
    match: {effectId: One(effectId), target},
    alert: authoredAlert("stopAttackingTarget"),
    resolve: ({event}: retaliationContext) => dict{"target": event.target},
  })

let cardinals = CompassGeometry.cardinals
let directions8 = CompassGeometry.directions8

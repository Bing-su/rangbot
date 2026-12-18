type actor = {matches: string => bool}
type world = {
  actor: string => actor,
  combatState: unit => ObservationFreshness.result<ObservedCombat.observation>,
}
type event = {abilityId: string, sourceId: string, targetId: string}
type context = {event: event, world: world}
type relation = | @as("self") Self | @as("other") Other | @as("unknown") Unknown
type classification = {relation: relation}
@module("#src/content/Responses.res.js")
external classifyTarget: context => classification = "classifyTarget"

let inCombat = context => ObservedCombat.observedInCombat(context.world.combatState())

let relation = context => {
  let {event, world} = context

  // A cast targeting its own caster does not identify a marker recipient.
  if world.actor(event.sourceId).matches(event.targetId) {
    Unknown
  } else {
    classifyTarget(context).relation
  }
}

type keys = {self: string, other: string, unknown: string}

let announce = (context, keys): EncounterDefinition.decision<'state> => {
  let alert = switch relation(context) {
  | Self => EncounterDefinition.authoredAlert(keys.self, ~options={severity: Alarm})
  | Other => EncounterDefinition.authoredAlert(keys.other)
  | Unknown => EncounterDefinition.authoredAlert(keys.unknown)
  }
  {alerts: [alert]}
}

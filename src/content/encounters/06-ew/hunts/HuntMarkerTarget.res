type world = WorldState.queries
type event = {abilityId: string, sourceId: string, targetId: string}
type context = {event: event, world: world}
let inCombat = context => ObservedCombat.observedInCombat(context.world.combatState(None))

let relation = context => {
  let {event, world} = context

  // A cast targeting its own caster does not identify a marker recipient.
  if world.actor(Some(event.sourceId)).matches(Some(event.targetId)) {
    Responses.Unknown
  } else {
    Responses.targetRelation(world, event.targetId)
  }
}

type keys = {self: string, other: string, unknown: string}

let announce = (context, keys): EncounterDefinition.decision<'state> => {
  let alert = switch relation(context) {
  | Self => EncounterDefinition.authoredAlert(keys.self, ~options=EncounterDefinition.alarm)
  | Other => EncounterDefinition.authoredAlert(keys.other)
  | Unknown => EncounterDefinition.authoredAlert(keys.unknown)
  }
  {alerts: [alert]}
}

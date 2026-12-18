type world = WorldState.queries

type context = {world: world}

let observedInCombat = (observation: ObservationFreshness.result<WorldState.combatObservation>) =>
  switch observation {
  | ObservationFreshness.Available({observation}) => observation.event.inGameCombat
  | Unobserved(_) | Stale(_) => false
  }

let inCombat = (context: context) => observedInCombat(context.world.combatState(None))

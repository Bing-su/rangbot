type combatEvent = {inGameCombat: bool}

type observation = {event: combatEvent}

type world = {combatState: unit => ObservationFreshness.result<observation>}

type context = {world: world}

let observedInCombat = observation =>
  switch observation {
  | ObservationFreshness.Available({observation}) => observation.event.inGameCombat
  | Unobserved(_) | Stale(_) => false
  }

let inCombat = (context: context) => observedInCombat(context.world.combatState())

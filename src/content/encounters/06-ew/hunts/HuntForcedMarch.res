type world
type event = {durationMs: float}
type context = {event: event, world: world}

let effectIds = ForcedMarch.effectIds
@module("#src/content/Responses.res.js") external isYou: context => bool = "isYou"
let beforeExpiry = leadMs =>
  ({event}: context) => ReactionTiming.remaining(event.durationMs, leadMs)

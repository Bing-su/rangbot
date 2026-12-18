// Requests and results use the same fields as the validated host protocol.
type required = | @as("heading") Heading | @as("health") Health
type timing = {maxAgeMs: float, timeoutMs: float, notBeforeMs?: float}
type request
type byActors = {...timing, actorIds: array<string>, required?: array<required>}
type byName = {...timing, targetName: string}
type byNpc = {...timing, bnpcId: float, required?: array<required>}

external actors: byActors => request = "%identity"
external named: byName => request = "%identity"
external npc: byNpc => request = "%identity"

type health = {current: float, maximum: float}
type sample = {
  actorId: string,
  bnpcId?: float,
  x: float,
  y: float,
  z?: float,
  heading?: float,
  health?: health,
  sampledAtMs: float,
}
@tag("kind")
type reply =
  | @as("positions") Positions({positions: array<sample>, sampledAtMs?: float})
  | @as("distance") Distance({distance: float, sampledAtMs: float})
  | @as("unavailable") UnavailableReply({reason?: string})

@tag("kind")
type outcome =
  | ...reply
  | @as("stale") Stale({})
  | @as("timeout") Timeout({})

let kind = (outcome: outcome) =>
  switch outcome {
  | Positions(_) => "positions"
  | Distance(_) => "distance"
  | UnavailableReply(_) => "unavailable"
  | Stale(_) => "stale"
  | Timeout(_) => "timeout"
  }

let positions = (outcome: option<outcome>) =>
  switch outcome {
  | Some(Positions({positions})) => Some(positions)
  | _ => None
  }

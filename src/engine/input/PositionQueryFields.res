// Requests and results use the same fields as the validated host protocol.
type required = | @as("heading") Heading | @as("health") Health
type timing = {maxAgeMs: float, timeoutMs: float, notBeforeMs?: float}
type request
type byActors = {...timing, actorIds: array<string>, required?: array<required>}
type byNpc = {...timing, bnpcId: float, required?: array<required>}

external actors: byActors => request = "%identity"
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
type outcome
@get external kind: outcome => string = "kind"
@get external positionsField: outcome => array<sample> = "positions"

let positions = outcome =>
  switch outcome {
  | Some(outcome) if kind(outcome) == "positions" => Some(positionsField(outcome))
  | _ => None
  }

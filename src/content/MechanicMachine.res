open EncounterDefinition
type world = WorldState.queries
type delivery<'message> = Ignore | Now('message)
type timer<'message> =
  | After(float, 'message)
  | Keep(float, 'message)
  | Replace(float, 'message)
  | Cancel('message)

type output<'message> = {
  ...MechanicHandler.output,
  timers?: array<timer<'message>>,
}
type decision<'state, 'message> = {...output<'message>, localState?: 'state}
type capture<'message> = {message: 'message}
type command<'message> = {action: RuleTask.timerAction, delayMs: float, capture: capture<'message>}
type timed<'decision, 'message>
@val @scope("Object")
external attach: (
  dict<unit>,
  'decision,
  {"timers": array<command<'message>>},
) => timed<'decision, 'message> = "assign"

let withTimers = (decision, timers) => {
  let command = (action, delayMs, message) => {action, delayMs, capture: {message: message}}
  let commands = timers->Array.map(timer =>
    switch timer {
    | After(ms, message) => command(RuleTask.After, ms, message)
    | Keep(ms, message) => command(RuleTask.Keep, ms, message)
    | Replace(ms, message) => command(RuleTask.Replace, ms, message)
    | Cancel(message) => command(RuleTask.Cancel, 0.0, message)
    }
  )
  attach(dict{}, decision, {"timers": commands})
}

type input<'state, 'event> = {localState: 'state, event: 'event, world: world}
type environment<'message> = {world: world, clock: RuleTask.clock<'message>}
type due<'state, 'message> = {
  ...environment<'message>,
  localState: 'state,
  capture: capture<'message>,
}
type binding<'state, 'event, 'message, 'match> = {
  initialLocalState: unit => 'state,
  policyId: string,
  match: 'match,
  suppressMs?: float,
  route: input<'state, 'event> => option<capture<'message>>,
  postRun: due<'state, 'message> => timed<MechanicHandler.decision<'state>, 'message>,
}
external bind: binding<'state, 'event, 'message, 'match> => MechanicHandler.binding = "%identity"

// Capture only the message. The reducer reads the committed state and world at delivery.
let listen = (
  kind,
  match,
  id,
  ~suppressMs=?,
  receive,
  react: ('s, 'm, environment<'m>) => decision<'s, 'm>,
  initial,
) => {
  let route = ({localState, event, world}: input<_, _>) => {
    switch receive(localState, event, world) {
    | Ignore => None
    | Now(message) => Some({message: message})
    }
  }
  let postRun = ({localState, capture, world, clock}: due<_, _>) => {
    let result: decision<_, _> = react(localState, capture.message, {world, clock})
    let {?localState, ?alerts, ?diagnostic, ?retract, ?timers} = result
    let output: MechanicHandler.decision<_> = {?localState, ?alerts, ?diagnostic, ?retract}
    withTimers(output, timers->Option.getOr([]))
  }
  (kind, bind({initialLocalState: initial, policyId: id, match, ?suppressMs, route, postRun}))
}

type castEvent = {
  abilityId: string,
  x: CompassGeometry.logCoordinate,
  y: CompassGeometry.logCoordinate,
}
type executionEvent = {abilityId: string, sourceId: string}
type gainEvent = {effectId: string, targetId: string, durationMs: float}
let cast = (match: castMatch, id, ~suppressMs=?, receive: (_, castEvent, world) => delivery<_>) =>
  (react, initial) => listen("StartsUsing", match, id, ~suppressMs?, receive, react, initial)
let execution = (
  match: executionMatch,
  id,
  ~suppressMs=?,
  receive: (_, executionEvent, world) => delivery<_>,
) => (react, initial) => listen("ActionExecution", match, id, ~suppressMs?, receive, react, initial)
let gain = (match: effectMatch, id, ~suppressMs=?, receive: (_, gainEvent, world) => delivery<_>) =>
  (react, initial) => listen("GainsEffect", match, id, ~suppressMs?, receive, react, initial)

let system = (match: systemMatch, id, message) =>
  (react, initial) =>
    listen("SystemLogMessage", match, id, (_, _, _) => Now(message), react, initial)

let onCast = (source: castSource<_>, id, ~suppressMs=?, message) =>
  cast(source.match, id, ~suppressMs?, (_, event, _) => Now(
    message(source.decode(event.abilityId), event),
  ))

type listener<'state, 'message> = (
  ('state, 'message, environment<'message>) => decision<'state, 'message>,
  unit => 'state,
) => (string, MechanicHandler.binding)

let make = (~id, ~initial, ~react, ~collectors=[], inputs: array<listener<_, _>>) => {
  let reactions = inputs->Array.map(input => initial => input(react, initial))
  MechanicHandler.make(~id, ~initial, collectors->Array.concat(reactions))
}

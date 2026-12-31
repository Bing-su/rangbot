open EncounterDefinition

type context<'local, 'event> = {
  localState: 'local,
  event: 'event,
  world: WorldState.queries,
  nowMs: float,
}
type output = {
  alerts?: array<authoredAlert>,
  diagnostic?: diagnostic,
  retract?: array<string>,
}
type decision<'local> = {...output, localState?: 'local}
type admission<'local, 'context, 'match, 'kind> = {
  match: 'match,
  task?: pendingTask<'context>,
  condition?: 'context => bool,
  preRun?: 'context => 'local,
  delayMs?: delay<'context, 'kind>,
  suppressMs?: float,
}
type rule<'local, 'event, 'match, 'kind, 'warning> = {
  ...admission<'local, context<'local, 'event>, 'match, 'kind>,
  @as("policyId") id?: string,
  alert?: authoredAlert,
  response?: 'warning,
  collect?: context<'local, 'event> => 'local,
  postRun?: context<'local, 'event> => decision<'local>,
}

// Some handlers also read encounter state or carry a receipt snapshot to a
// guarded decision. The local factory still belongs to the mechanic.
type sharedContext<'local, 'state, 'event> = {...context<'local, 'event>, state: 'state}
type delivery<'local, 'state, 'event, 'snapshot> = {
  ...sharedContext<'local, 'state, 'event>,
  capture: 'snapshot,
}
type sharedDecision<'local, 'state> = {...EncounterDefinition.decision<'state>, localState?: 'local}
type sharedRule<'local, 'state, 'event, 'match, 'snapshot> = {
  ...admission<'local, sharedContext<'local, 'state, 'event>, 'match, unknown>,
  updateState?: sharedContext<'local, 'state, 'event> => 'state,
  capture?: sharedContext<'local, 'state, 'event> => 'snapshot,
  guard?: delivery<'local, 'state, 'event, 'snapshot> => bool,
  postRun?: delivery<'local, 'state, 'event, 'snapshot> => sharedDecision<'local, 'state>,
}

type binding
type factory<'local> = {initialLocalState: unit => 'local}
type handler<'local> = (unit => 'local) => (string, binding)

// Every handler can be the first event of a pull, including after a reset.
@val @scope("Object")
external attach: (factory<'local>, rule<'local, 'event, 'match, 'kind, 'warning>) => binding =
  "assign"

@val @scope("Object")
external attachShared: (
  factory<'local>,
  sharedRule<'local, 'state, 'event, 'match, 'snapshot>,
) => binding = "assign"

let handler = (kind, rule: rule<'local, _, _, _, _>): handler<'local> =>
  initial => (kind, attach({initialLocalState: initial}, rule))
let shared = (kind, rule: sharedRule<'local, _, _, _, _>): handler<'local> =>
  initial => (kind, attachShared({initialLocalState: initial}, rule))

let cast = (rule: rule<_, _, castMatch, abilityEvent, castWarning>) => handler("StartsUsing", rule)
let hit = (rule: rule<_, _, castMatch, abilityEvent, selectable<hitInput>>) =>
  handler("ActionEffect", rule)
let castExtra = (rule: rule<_, _, castExtraMatch, castExtraEvent, warningOutput>) =>
  handler("StartsUsingExtra", rule)
let hitExtra = (rule: rule<_, _, castExtraMatch, unknown, warningOutput>) =>
  handler("AbilityExtra", rule)
let system = (rule: rule<_, _, systemMatch, systemEvent, warningOutput>) =>
  handler("SystemLogMessage", rule)
let tether = (rule: rule<_, _, tetherMatch, tetherEvent, selectable<tetherInput>>) =>
  handler("Tether", rule)
let marker = (rule: rule<_, _, markerMatch, markerEvent, markerWarning>) =>
  handler("headMarker", rule)
let gain = (rule: rule<_, _, effectMatch, effectEvent, selectable<gainInput>>) =>
  handler("GainsEffect", rule)
let loss = (rule: rule<_, _, effectMatch, effectEvent, selectable<effectInput>>) =>
  handler("LosesEffect", rule)
let countedGain = (rule: rule<_, _, countedEffectMatch, effectEvent, selectable<gainInput>>) =>
  handler("GainsEffect", rule)
let executionSources = (rule: rule<_, _, abilitySourceMatch, executionEvent, executionWarning>) =>
  handler("ActionExecution", rule)
let execution = (rule: rule<_, _, executionMatch, executionEvent, executionWarning>) =>
  handler("ActionExecution", rule)

let resetOnExecution = match => initial => execution({match, collect: _ => initial()})(initial)

let make = (~id, ~initial: unit => 'local, handlers: array<handler<'local>>) => {
  let events = Dict.make()
  handlers->Array.forEach(install => {
    let (kind, binding) = install(initial)
    switch events->Dict.get(kind) {
    | Some(bindings) => bindings->Array.push(binding)->ignore
    | None => events->Dict.set(kind, [binding])
    }
  })
  bindEventGroup({id, events})
}

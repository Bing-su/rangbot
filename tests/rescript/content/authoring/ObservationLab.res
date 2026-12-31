open EncounterDefinition

type cast = {abilityId: string}
type effect = {effectId: string, targetId: string}
type link = {id: string, sourceId: string, targetId: string}
type observation<'event, 'value, 'kind, 'filter> = {
  eventKind: 'kind,
  match: 'filter,
  read: 'event => 'value,
}

let bossCasts = (boss: enemy, entries) => {
  let table = matchAbility(entries)
  let match: castMatch = {source: boss.name, abilityId: Many(table.keys)}
  {eventKind: StartsUsing, match, read: (event: cast) => table.require(event.abilityId)}
}

let effects = entries => {
  let table = matchEffects(entries)
  let match: effectMatch = {effectId: Many(table.keys)}
  {
    eventKind: GainsEffect,
    match,
    read: (event: effect) => (event.targetId, table.require(event.effectId)),
  }
}

let tethers = entries => {
  let table = matchTethers(entries)
  let match: tetherMatch = {id: Many(table.keys)}
  {
    eventKind: Tether,
    match,
    read: (event: link) => (event.sourceId, event.targetId, table.require(event.id)),
  }
}

type timing = Now | AfterFirst(float) | AfterLast(float)
type context<'state, 'event> = {state: 'state, event: 'event}
type rule<'state>
external trigger: rule<'state> => trigger = "%identity"
type program<'state> = {initial: unit => 'state, rules: array<rule<'state>>}

external bind: decisionRule<'kind, 'filter, context<'state, 'event>, 'state> => rule<'state> =
  "%identity"

let observe = (id, observation, ~collect=?, ~timing=Now, ~decide=?, ()) => {
  let apply = (f, {state, event}: context<_, _>) => f(state, observation.read(event))
  let (delayMs, task) = switch timing {
  | Now => (None, None)
  | AfterFirst(ms) => (Some(Fixed(ms)), Some({policy: KeepPending}))
  | AfterLast(ms) => (Some(Fixed(ms)), Some({policy: ReplacePending}))
  }
  bind({
    id,
    eventKind: observation.eventKind,
    match: observation.match,
    ?delayMs,
    ?task,
    updateState: ?(collect->Option.map(f => apply(f, _))),
    postRun: ?(decide->Option.map(f => apply(f, _))),
  })
}

let collect = (id, observation, f) => observe(id, observation, ~collect=f, ())
let decide = (id, observation, f) => observe(id, observation, ~decide=f, ())

open EncounterDefinition
module H = MechanicHandler
type item<'s> = trigger
type part<'s, 'l> = H.handler<'l>
type observation<'event, 'match> = string
let cast: observation<castInput, castMatch> = "StartsUsing"
let gain: observation<gainInput, effectMatch> = "GainsEffect"
let loss: observation<effectInput, effectMatch> = "LosesEffect"
let tether: observation<tetherInput, tetherMatch> = "Tether"
let execution: observation<ActionExecutions.execution, executionMatch> = "ActionExecution"
let hit: observation<hitInput, castMatch> = "ActionEffect"
let added: observation<unknown, combatantNameMatch> = "AddedCombatant"

type context<'s, 'event> = {state: 's, event: 'event, world: WorldState.queries, nowMs: float}
type boss<'s> = {
  cast: (
    string,
    array<string>,
    castWarning,
    ~condition: context<'s, castInput> => bool=?,
    ~updateState: context<'s, castInput> => 's=?,
    ~at: castTime=?,
    ~suppressMs: float=?,
    ~cancelOn: taskCancellation=?,
  ) => item<'s>,
  decideCast: (
    string,
    array<string>,
    context<'s, castInput> => decision<'s>,
    ~at: castTime=?,
    ~suppressMs: float=?,
    ~cancelOn: taskCancellation=?,
  ) => item<'s>,
  decideExecution: (
    string,
    array<string>,
    executionCheck<'s, WorldState.queries> => decision<'s>,
    ~delayMs: float=?,
    ~suppressMs: float=?,
    ~cancelOn: taskCancellation=?,
  ) => item<'s>,
  execute: (
    string,
    array<string>,
    executionWarning,
    ~condition: executionCheck<'s, WorldState.queries> => bool=?,
    ~delayMs: float=?,
    ~suppressMs: float=?,
  ) => item<'s>,
  hit: (
    string,
    array<string>,
    selectable<hitInput>,
    ~targetIndex: int=?,
    ~condition: context<'s, hitInput> => bool=?,
    ~delayMs: float=?,
    ~suppressMs: float=?,
  ) => item<'s>,
}
type mechanic<'s, 'l> = {
  on: 'event 'match 'snapshot. (
    observation<'event, 'match>,
    H.sharedRule<'l, 's, 'event, 'match, 'snapshot>,
  ) => part<'s, 'l>,
}
type scope<'s> = {
  boss: string => boss<'s>,
  mechanic: 'l. (
    ~id: string,
    ~initial: unit => 'l,
    mechanic<'s, 'l> => array<part<'s, 'l>>,
  ) => item<'s>,
}

let boss = source => {
  let b = enemy(source)
  {
    cast: b.cast,
    decideCast: b.decideCast,
    execute: b.execute,
    decideExecution: b.decideExecution,
    hit: b.hit,
  }
}
let mechanic = (~id, ~initial, build) => H.make(~id, ~initial, build({on: H.shared}))
let define = (
  ~id,
  ~zoneId,
  ~initialState: unit => 's,
  build: scope<'s> => array<item<'s>>,
): definition<'s> => {
  id,
  zoneId,
  initialState,
  triggers: build({boss, mechanic}),
}

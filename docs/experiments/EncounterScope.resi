open EncounterDefinition
module H = MechanicHandler
type item<'s>
type part<'s, 'l>
type observation<'event, 'match>
let cast: observation<castInput, castMatch>
let gain: observation<gainInput, effectMatch>
let loss: observation<effectInput, effectMatch>
let tether: observation<tetherInput, tetherMatch>
let execution: observation<ActionExecutions.execution, executionMatch>
let hit: observation<hitInput, castMatch>
let added: observation<unknown, combatantNameMatch>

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
let define: (
  ~id: string,
  ~zoneId: zones,
  ~initialState: unit => 's,
  scope<'s> => array<item<'s>>,
) => definition<'s>

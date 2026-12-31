open EncounterDefinition

type primary = {...ActionExecutions.fields, target: string, targetId: string}
type context<'state> = {state: 'state, event: primary, world: WorldState.queries}
type startContext<'state> = {state: 'state, event: ActionExecutions.fields}
type damageContext<'state> = {state: 'state}

// The execution may arrive on a secondary row. Only its own primary can claim
// the call, and damage closes the opportunity even if that row never arrived.
let rules = (
  ~source,
  ~damage,
  ~pending: RaidCollector.field<'state, Null.t<string>>,
  ~onStart=state => state,
  ~requireName,
  warn: context<'state> => authoredAlert,
) => {
  let close = state => pending.write(state, Null.null)
  let abilityId = One("8AEF")
  [
    bindExecution({
      id: "sable-thread-start",
      eventKind: ActionExecution,
      match: {abilityId, source},
      updateState: ({state, event}: startContext<_>) =>
        pending.write(onStart(state), Null.make(ActionExecutions.actionExecutionKey(event))),
    }),
    bindExecution({
      id: "sable-thread-damage",
      eventKind: ActionExecution,
      match: {abilityId: One(damage), source},
      updateState: ({state}: damageContext<_>) => close(state),
    }),
    bindAbility({
      id: "sable-thread",
      eventKind: ActionEffect,
      match: {abilityId, source, targetIndex: 0},
      condition: ({state, event}: context<_>) =>
        (!requireName || event.target != "") &&
          pending.read(state) ==
            Null.make(ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields))),
      postRun: (context: context<_>) => {
        state: close(context.state),
        alerts: [warn(context)],
      },
    }),
  ]
}

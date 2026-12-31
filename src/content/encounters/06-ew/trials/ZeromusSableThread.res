open EncounterDefinition

type primary = {...ActionExecutions.fields, target: string, targetId: string}
// Only an observed start establishes the occurrence, even if damage arrives first.
type occurrence = | @as("first") First | @as("later") Later
type progress = {occurrence?: occurrence, pending?: string}
type context = Mechanic.context<progress, primary>

// The execution may arrive on a secondary row. Only its own primary can claim
// the call, and damage closes the opportunity even if that row never arrived.
let rule = (~source, ~damage, ~requireName, warn: context => authoredAlert) => {
  let abilityId = One("8AEF")
  let close = progress => {occurrence: ?progress.occurrence}
  Mechanic.make(
    ~id="sable-thread",
    ~initial=(): progress => {},
    [
      Mechanic.execution({
        match: {abilityId, source},
        collect: ({event, localState}) => {
          occurrence: localState.occurrence->Option.isNone ? First : Later,
          pending: ActionExecutions.actionExecutionKey(event),
        },
      }),
      Mechanic.execution({
        match: {abilityId: One(damage), source},
        collect: ({localState}) => close(localState),
      }),
      Mechanic.hit({
        match: {abilityId, source, targetIndex: 0},
        condition: ({event, localState}: context) => {
          let key = ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields))
          (!requireName || event.target != "") && localState.pending == Some(key)
        },
        postRun: context => {
          localState: close(context.localState),
          alerts: [warn(context)],
        },
      }),
    ],
  )
}

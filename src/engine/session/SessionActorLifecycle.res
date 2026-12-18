module Lifecycle = SessionLifecycle
module Frame = SessionFrame

type validation = {data: option<string>}
type schema
@get external actor: SessionInput.logEvent => option<string> = "id"
@get external target: SessionInput.logEvent => option<string> = "targetId"
@get external memoryChange: SessionInput.logEvent => option<string> = "change"
@module("../ActorIdentity.res.js")
external sameActor: (option<string>, option<string>) => bool = "sameActor"
@module("../ActorIdentity.res.js") external actorIdSchema: schema = "actorIdSchema"
@module("./RuleMatcher.res.js") @scope("encounterLogRule")
external matchingEvent: (
  SessionInput.logEvent,
  option<ActionExecutions.execution>,
  Frame.matcher,
) => option<SessionInput.logEvent> = "matchingEvent"
@send external safeParse: (schema, string) => validation = "safeParse"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
external lifecycleState: Frame.t => Lifecycle.state = "%identity"

let withLifecycle = (current: Frame.t, next: Lifecycle.state): Frame.t => {
  ...current,
  defeatedActorId: next.defeatedActorId,
  rootActorId: next.rootActorId,
  encounterReset: next.encounterReset,
}
let rootFailure = (current: Frame.t, reason) => {
  ...current,
  contentFailures: current.contentFailures->Array.concat([
    {hook: "rootActor", messageKey: "rootActor", reason},
  ]),
}
let bindRoot = (current, event, binding) =>
  try {
    switch binding(event->LogFields.contentEvent->freeze) {
    | None => current
    | Some(actor) =>
      switch safeParse(actorIdSchema, actor).data {
      | None => rootFailure(current, "invalidResult")
      | Some(id) => withLifecycle(current, Lifecycle.bindRoot(lifecycleState(current), id))
      }
    }
  } catch {
  | _ => rootFailure(current, "exception")
  }

let actorChange = (current: Frame.t, event: SessionInput.logEvent) =>
  switch event.kind {
  | "AddedCombatant" if sameActor(actor(event), current.defeatedActorId) => Lifecycle.Respawned
  | "WasDefeated" if sameActor(target(event), current.rootActorId) => Lifecycle.Defeated
  | "RemovedCombatant" if sameActor(actor(event), current.rootActorId) => Lifecycle.Removed
  | "CombatantMemory"
    if memoryChange(event) == Some("Remove") && sameActor(actor(event), current.rootActorId) =>
    Lifecycle.Removed
  | _ => Lifecycle.Unchanged
  }

let update = (observed: Frame.t) => {
  let event = observed.logEvent
  let transition = WorldState.combatTransition(observed.world, observed.sequence)
  if (
    observed.zoneId != Some(observed.encounter.zoneId) ||
      (event->Option.isNone && transition->Option.isNone)
  ) {
    observed
  } else {
    let matchers = observed.encounter.resetOn
    let execution = observed.actionObservation->Option.flatMap(observation => observation.execution)
    let logReset =
      event->Option.mapOr(false, event =>
        matchers->Array.some(matcher =>
          matcher.combatTransition->Option.isNone &&
            matchingEvent(event, execution, matcher)->Option.isSome
        )
      )
    let combatReset = transition->Option.flatMap(transition => {
      let edge = transition == WorldState.Entered ? "entered" : "left"
      matchers->Array.some(matcher =>
        matcher.combatTransition == Some("changed") || matcher.combatTransition == Some(edge)
      )
        ? Some(transition)
        : None
    })
    let lifecycle = Lifecycle.advance(
      lifecycleState(observed),
      {
        actor: event->Option.mapOr(Lifecycle.Unchanged, actorChange(observed, _)),
        logReset,
        combatReset,
      },
    )
    let current = lifecycle->Option.mapOr(observed, withLifecycle(observed, _))
    switch (event, current.encounterReset, current.encounter.rootActor) {
    | (Some(event), None, Some(binding)) =>
      let relevant =
        current.encounter.encounterLogRules->Array.some(rule =>
          rule.scope != "territory" && matchingEvent(event, execution, rule.on)->Option.isSome
        )
      relevant ? bindRoot(current, event, binding) : current
    | _ => current
    }
  }
}

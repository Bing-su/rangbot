module Lifecycle = SessionLifecycle
module Frame = SessionFrame

@get external actor: SessionInput.logEvent => option<string> = "id"
@get external target: SessionInput.logEvent => option<string> = "targetId"
@get external memoryChange: SessionInput.logEvent => option<string> = "change"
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
      switch ZodSchema.safeParse(ActorIdentity.actorIdSchema, actor).data->Option.getOr(None) {
      | None => rootFailure(current, "invalidResult")
      | Some(id) => withLifecycle(current, Lifecycle.bindRoot(lifecycleState(current), id))
      }
    }
  } catch {
  | _ => rootFailure(current, "exception")
  }

let actorChange = (current: Frame.t, event: SessionInput.logEvent) =>
  switch event.kind {
  | "AddedCombatant" if ActorIdentity.sameActor(actor(event), current.defeatedActorId) =>
    Lifecycle.Respawned
  | "WasDefeated" if ActorIdentity.sameActor(target(event), current.rootActorId) =>
    Lifecycle.Defeated
  | "RemovedCombatant" if ActorIdentity.sameActor(actor(event), current.rootActorId) =>
    Lifecycle.Removed
  | "CombatantMemory"
    if memoryChange(event) == Some("Remove") &&
      ActorIdentity.sameActor(actor(event), current.rootActorId) =>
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
    let execution =
      observed.actionObservation
      ->Option.flatMap(observation => observation.execution)
      ->Option.map(RuleMatcher.executionEvent)
    let logReset = event->Option.mapOr(false, event =>
      matchers->Array.some(matcher =>
        Frame.logReset(matcher)
        ->Option.flatMap(rule => RuleMatcher.matchingEvent(Some(event), execution, rule))
        ->Option.isSome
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
          rule.scope != "territory" &&
            RuleMatcher.matchingEvent(Some(event), execution, rule.on)->Option.isSome
        )
      relevant ? bindRoot(current, event, binding) : current
    | _ => current
    }
  }
}

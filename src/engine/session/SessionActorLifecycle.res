module Lifecycle = SessionLifecycle
module Frame = SessionFrame

@get external target: SessionInput.logEvent => option<string> = "targetId"
@val @scope("Object") external freeze: 'value => 'value = "freeze"
external lifecycleState: Frame.t => Lifecycle.state = "%identity"

let withLifecycle = (current: Frame.t, next: Lifecycle.state): Frame.t => {
  ...current,
  defeatedActorIds: next.defeatedActorIds,
  rootActorId: next.rootActorId,
  encounterReset: next.encounterReset,
}
let rootFailure = (current: Frame.t, reason) => {
  ...current,
  contentFailures: current.contentFailures->Array.concat([
    {hook: "rootActor", messageKey: "rootActor", reason},
  ]),
}
type admission = Observe(Frame.t) | IgnoreDefeated

let checkRoot = (current, event, binding, ~canBind) =>
  try {
    switch binding(event->LogFields.contentEvent->freeze) {
    | None => Observe(current)
    | Some(actor) =>
      switch ZodSchema.safeParse(ActorIdentity.actorIdSchema, actor).data->Option.getOr(None) {
      | None => Observe(rootFailure(current, "invalidResult"))
      | Some(id) =>
        switch Lifecycle.bindRoot(lifecycleState(current), id) {
        | Some(next) => Observe(canBind ? withLifecycle(current, next) : current)
        | None => IgnoreDefeated
        }
      }
    }
  } catch {
  | _ => Observe(rootFailure(current, "exception"))
  }

let actorChange = (current: Frame.t, event: SessionInput.logEvent) =>
  switch WorldLog.actorChange(event) {
  | Some(Added(id) | MemoryAdded(id)) if current.defeatedActorIds->Array.length > 0 =>
    switch ActorIdentity.normalizeActorId(id) {
    | Some(actor) if current.defeatedActorIds->Array.includes(actor) => Lifecycle.Respawned(actor)
    | _ => Lifecycle.Unchanged
    }
  | Some(Removed(id)) if ActorIdentity.sameActor(Some(id), current.rootActorId) => Lifecycle.Removed
  | None if event.kind == "WasDefeated" =>
    switch current.rootActorId {
    | Some(id) if ActorIdentity.sameActor(target(event), Some(id)) => Lifecycle.Defeated(id)
    | _ => Lifecycle.Unchanged
    }
  | _ => Lifecycle.Unchanged
  }

let update = (observed: Frame.t) => {
  let event = observed.logEvent
  let transition = WorldState.combatTransition(observed.world, observed.sequence)

  // A fresh territory entry invalidates actor identities even when the zone ID is reused.
  if observed.sourceChange == Some(TerritoryNotice) && observed.encounter.rootActor->Option.isSome {
    Observe({...observed, rootActorId: None, defeatedActorIds: [], encounterReset: Some(Ended)})
  } else if (
    observed.zoneId != Some(observed.encounter.zoneId) ||
      (event->Option.isNone && transition->Option.isNone)
  ) {
    Observe(observed)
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
      let matches = matcher =>
        RuleMatcher.matchingEvent(Some(event), execution, matcher)->Option.isSome
      let canBind =
        current.encounter.encounterLogRules->Array.some(rule =>
          rule.scope != "territory" && matches(rule.on)
        )
      // A cancellation-only row can invalidate work but cannot establish a new root.
      let canCancel = () =>
        current.defeatedActorIds->Array.length > 0 &&
          current.logRuleTasks->Array.some(task =>
            task.rule.scope != "territory" &&
              SessionInitialize.cancellationMatcher(task.rule)->Option.mapOr(false, matches)
          )
      if canBind || canCancel() {
        checkRoot(current, event, binding, ~canBind)
      } else {
        Observe(current)
      }
    | _ => Observe(current)
    }
  }
}

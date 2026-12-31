open SessionFrame
open SessionWork

let react = (
  target: t,
  replacements,
  handler: MechanicPlan.handler,
  ownerId,
  roundGroup,
  inputs: Task.observations,
  sequence,
) => {
  let {rule, ordinal, owner, _} = handler
  try {
    let instance = rule.instance->Option.flatMap(key => key(inputs.event))
    let key = Task.stateKey(owner.id, ownerId, instance)
    let prior = InstanceStore.get(target.logRuleState, key)
    let invalid = () => Effects.report(target, rule, "invalidResult")
    if (
      (rule.instance->Option.isSome && !Validate.key(instance)) ||
        (prior->Option.isNone &&
          InstanceStore.size(target.logRuleState) >= Outputs.maximumOwnedEntries)
    ) {
      invalid()
    } else {
      let publish = (localState, suppressions) => {
        target.logRuleState = InstanceStore.set(
          target.logRuleState,
          key,
          {ownerId, roundGroup, localState, suppressions},
        )
      }
      let factory = owner.contract.groupFactory ? owner.initial : rule.initialLocalState
      switch Callbacks.admit(~factory, rule, inputs, prior, target) {
      | Invalid => invalid()
      | Deferred => ()
      | Collected(value) => publish(value, Task.suppressions(prior))
      | Admitted(result) =>
        let task: Task.t = {
          rule,
          ownerId,
          roundGroup,
          sequence,
          stateKey: key,
          event: inputs.event,
          order: rule.order->Option.getOr(ordinal),
          invocation: target.invocationOffset +. ordinal,
          dueMs: result.dueMs,
          taskKey: result.taskKey,
          capture: result.capture,
        }
        let base: Task.executionState = {
          localState: result.localState,
          sharedState: result.sharedState,
        }
        commitRoundTask(target, replacements, task, base)->Option.forEach(next => {
          if next.sharedState->Option.isSome {
            target.sharedState = next.sharedState
            publish(
              next.localState,
              Task.admittedWindows(prior, rule, target.elapsedMs, result.suppressUntilMs),
            )
          }
          acceptBoundaries(target, replacements, rule)
        })
      }
    }
  } catch {
  | _ => Effects.report(target, rule, "exception")
  }
}

let receive = (target: t, root, phase) =>
  observe(target, (row, execution, world, replacements) => {
    let current = target.structured->Option.flatMap(timeline => timeline.frame.phaseId)
    switch target.sequence {
    | None => ()
    | Some(sequence) =>
      target.logRuleState.plan->Array.forEach(handler => {
        let owner = switch handler.scope {
        | Encounter => root
        | Phase => phase
        | Territory => territoryOwner(target)
        }
        let allowed =
          handler.rule.phases->Option.mapOr(
            true,
            phases => phases->Array.some(id => Some(id) == current),
          )
        switch (owner, MechanicPlan.match(handler.observation, row, execution)) {
        | (Some(id), Some(event)) if allowed =>
          // An earlier handler on this very row may have opened or closed a round.
          let group = handler.rule.groupId
          let admission = Rounds.admit(target.rounds, group)
          if admission != Rounds.Closed {
            react(
              target,
              replacements,
              handler,
              id,
              admission == Rounds.Active ? group : None,
              {context: target.triggerContext, nowMs: target.elapsedMs, world, event},
              sequence,
            )
          }
        | _ => ()
        }
      })
    }
  })

let apply = (update: SessionStructuredTimeline.structuredUpdate, previous: t, event) => {
  let {session: current, cues: timeline, _} = update
  let encounter = current.encounter
  if (
    encounter.encounterLogRules->Array.length == 0 &&
    encounter.initialState->Option.isNone &&
    !(encounter.timelineTriggers->Array.some(trigger => trigger.outputId->Option.isSome))
  ) {
    through(timeline, current, current.elapsedMs -. 1.0, ~previous)
    finishCues(timeline, current)
    current.positionRequests->Array.length == 0 ? current : {...current, positionRequests: []}
  } else {
    let scopes = scopeList(current)
    let root = scopes->Array.find(scope => scope.parentId->Option.isNone)
    let rootId = root->Option.map(scope => scope.id)
    let phase =
      rootId->Option.flatMap(id => scopes->Array.find(scope => scope.parentId == Some(id)))
    let owner = mechanicOwner(current, previous, rootId)
    let sameTerritory = current.sourceChange->Option.isNone
    let active = ownerId =>
      Some(ownerId) == owner ||
      sameTerritory && Some(ownerId) == territoryOwner(current) ||
      scopes->Array.some(scope => scope.id == ownerId)
    let sameEncounter = owner->Option.isSome && owner == previous.mechanicOwner
    let earlier = advanceEarlier(previous, update, sameEncounter, sameTerritory)
    let target = projectOwned(current, earlier, active)
    target.mechanicOwner = owner
    let prior = earlier->Option.getOr(previous)
    prior.logRuleTasks->Array.forEach(task => {
      if !active(task.ownerId) {
        let closedAt = min(target.elapsedMs, update.closesAt(task.ownerId))
        Effects.trace(target, task, "cancel", "ownerClosed", closedAt)
      }
    })
    Outputs.retractClosedOutputs(target, previous)
    if sameEncounter {
      let ownerFrame = earlier->Option.getOr(current)
      target.sharedState = ownerFrame.sharedState
    } else {
      target.sharedState = owner->Option.isNone
        ? Some(Callbacks.emptyState)
        : Callbacks.initializeEncounter(target)
      target.rounds = Rounds.clear(target.rounds)
    }
    if target.sharedState->Option.isSome {
      receive(target, owner, phase->Option.map(scope => scope.id))
    }
    finishCues(timeline, target)
    Outputs.deliverKeyedCues(target, active, target.elapsedMs)
    finishInput(target, event)
    target
  }
}

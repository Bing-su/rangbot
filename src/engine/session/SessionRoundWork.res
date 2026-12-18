let acceptBoundary = (target: SessionFrame.t, trigger) =>
  switch MechanicRounds.accept(target.rounds, trigger) {
  | None => []
  | Some(change) =>
    target.rounds = change.rounds
    let closed = change.discarded->Set.fromArray
    target.logRuleState->Map.forEachWithKey((state, key) => {
      if state.roundGroup->Option.mapOr(false, group => closed->Set.has(group)) {
        target.logRuleState->Map.delete(key)->ignore
      }
    })
    let cancelledByRound = Map.make()
    target.logRuleTasks =
      target.logRuleTasks->Array.filter(task =>
        switch task.roundGroup {
        | Some(group) if closed->Set.has(group) =>
          switch cancelledByRound->Map.get(group) {
          | None => cancelledByRound->Map.set(group, [task])
          | Some(tasks) => tasks->Array.push(task)->ignore
          }
          false
        | _ => true
        }
      )
    change.discarded->Array.flatMap(group => cancelledByRound->Map.get(group)->Option.getOr([]))
  }

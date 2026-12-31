open EncounterDefinition
module S = EncounterScope
module Model = R12sReplicationModel
module Fight = R12sState

let rules = (fight: S.scope<Fight.state>) => {
  let boss = fight.boss("Lindwurm")
  [
    boss.cast("phase", ["B4DC"], callout("phase"), ~updateState=({state}) =>
      Fight.advancePhase(state, Replication1)
    ),
    fight.mechanic(~id="replication", ~initial=Model.emptyReplication, m => [
      m.on(
        S.added,
        {
          match: {name: "Understudy"},
          condition: ({state}) => state.phase == Replication1,
          updateState: ({state}) => {...state, phase: Replication2},
        },
      ),
      m.on(
        S.tether,
        {
          match: {id: One("0175")},
          condition: ({state}) => state.phase == Replication2,
          preRun: ({state, localState, event, world}) => {
            let direction = R12sGeometry.actorDirection(world.actorPosition, event.sourceId)
            switch (state.replicationCounter->Null.toOption, direction) {
            | (Some(1), Some(direction)) =>
              Model.collectClone(
                localState,
                {
                  cloneId: event.sourceId,
                  playerId: event.targetId,
                  direction,
                },
              )
            | (Some(2), Some(direction)) =>
              Model.collectLock(
                localState,
                {
                  sourceId: event.sourceId,
                  playerId: event.targetId,
                  direction: Null.make(direction),
                },
              )
            | _ => localState
            }
          },
        },
      ),
      m.on(
        S.execution,
        {
          match: {abilityId: One("B4D8"), source: "Lindwurm"},
          updateState: ({state, world}) =>
            R12sReplication.observeReplication(state, world.combatStart()->Option.isSome),
          delayMs: Fixed(100.0),
          postRun: ({state, localState, world}) => {
            let mine = Model.playerClone(localState, world.player.id)
            if (
              state.replicationCounter->Null.toOption == Some(2) &&
              localState.clones->Array.length == 8 &&
              mine->Option.isSome &&
              localState.locks->Array.length == 1 &&
              !localState.conflicting
            ) {
              {alerts: [authoredAlert("lock")]}
            } else {
              {}
            }
          },
        },
      ),
    ]),
    boss.decideCast("check", ["B4EC"], ({state, event}) =>
      state.replicationCounter->Null.toOption == Some(2) && event.castTimeMs == 1500.0
        ? announce("check")
        : {}
    ),
  ]
}

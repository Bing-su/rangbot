open EncounterDefinition
module Data = JeunoState

// Markers can precede the cast. A resolution without a cast closes the
// orphaned group, but a scheduled call still owns its markers until delivery.
let rules = (
  ~id,
  ~source,
  ~abilityId,
  ~markerId,
  ~durationMs,
  ~field: RaidCollector.field<Data.state, Data.cleave>,
  ~onClose=state => state,
  ~suppressMs=?,
  (),
) => {
  let attack: executionMatch = {source, abilityId: One(abilityId)}
  [
    bindMarker({
      id: id ++ "-collect",
      eventKind: HeadMarker,
      match: {markerId: One(markerId)},
      updateState: ({state, event}: Data.targetMarkerContext) =>
        RaidCollector.update(field, state, group =>
          switch EncounterActors.addDistinctPlayer(group.targets, event.targetId) {
          | Some(targets) => {...group, targets}
          | None => group
          }
        ),
    }),
    bindAbility({
      id: id ++ "-call",
      eventKind: StartsUsing,
      match: asCastMatch(attack),
      suppressMs: ?(suppressMs->Option.map(ms => Fixed(ms))),
      delayMs: Fixed(500.0),
      task: {policy: KeepPending},
      updateState: ({state}: Data.playerContext) =>
        RaidCollector.update(field, state, group => {...group, pending: true}),
      postRun: ({state, world}: Data.playerContext) => {
        let personal = field.read(state).targets->Array.some(world.player.matches)
        let key = personal ? "global.tankCleaveOnYou" : id ++ "-call.avoidCleave"
        {
          state: field.write(state, Data.emptyCleave)->onClose,
          alerts: [authoredAlert(key, ~options=Data.alertFor(durationMs))],
        }
      },
    }),
    bindExecution({
      id: id ++ "-resolved",
      eventKind: ActionExecution,
      match: attack,
      condition: ({state}: Data.stateContext) => !field.read(state).pending,
      updateState: ({state}: Data.stateContext) => field.write(state, Data.emptyCleave)->onClose,
    }),
  ]
}

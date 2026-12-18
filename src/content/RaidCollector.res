// A collector can replace its own part of the encounter state. It never
// needs a second declaration of the full encounter or a mutable draft.
type field<'encounter, 'part> = {
  read: 'encounter => 'part,
  write: ('encounter, 'part) => 'encounter,
}

let update = (field, state, reduce) => {
  let previous = field.read(state)
  let next = reduce(previous)
  previous === next ? state : field.write(state, next)
}

type memoryContext<'state> = {state: 'state, event: MemoryFields.event}

let onMemoryAdd = (~id, ~field, reduce) =>
  EncounterDefinition.bindMemory({
    id,
    eventKind: CombatantMemory,
    match: {change: One("Add")},
    updateState: ({state, event}: memoryContext<_>) =>
      update(field, state, part => reduce(part, event)),
  })

type gain = {targetId: string, target: string, effectId: string}
type gainContext<'state> = {state: 'state, event: gain, world: WorldState.queries}
type target = {id: option<string>, name: string, self: bool}

let onGain = (~id, ~field, handlers) => {
  let effects = EncounterDefinition.matchEffects(handlers)
  EncounterDefinition.bindEffect({
    id,
    eventKind: GainsEffect,
    match: {effectId: Many(effects.keys)},
    updateState: ({state, event, world}: gainContext<_>) =>
      switch effects.get(event.effectId) {
      | None => state
      | Some(reduce) =>
        let target = {
          id: world.actor(Some(event.targetId)).id,
          name: event.target,
          self: world.player.matches(Some(event.targetId)),
        }
        update(field, state, part => reduce(part, target))
      },
  })
}

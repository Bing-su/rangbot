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

type memoryKind = CombatantMemory
type change = Add
type memoryMatch = {change: change}
type memoryContext<'encounter, 'event> = {state: 'encounter, event: 'event}
type memoryTrigger<'encounter, 'event> = {
  id: string,
  eventKind: memoryKind,
  match: memoryMatch,
  updateState: memoryContext<'encounter, 'event> => 'encounter,
}

let onMemoryAdd = (~id, ~field, reduce) => {
  id,
  eventKind: CombatantMemory,
  match: {change: Add},
  updateState: ({state, event}) => update(field, state, part => reduce(part, event)),
}

type actor = {id: option<string>}
type player = {matches: string => bool}
type world = {actor: string => actor, player: player}
type gain = {targetId: string, target: string, effectId: string}
type gainContext<'encounter> = {state: 'encounter, event: gain, world: world}
type effectKind = GainsEffect
type effectMatch<'ids> = {effectId: 'ids}
type effectTrigger<'encounter, 'ids> = {
  id: string,
  eventKind: effectKind,
  match: effectMatch<'ids>,
  updateState: gainContext<'encounter> => 'encounter,
}

type target = {id: option<string>, name: string, self: bool}

type handler<'part> = ('part, target) => 'part

type effectTable<'ids, 'part> = {
  keys: 'ids,
  get: string => option<handler<'part>>,
}

let onGain = (
  ~id,
  ~field,
  ~matchEffects: array<(string, handler<'part>)> => effectTable<'ids, 'part>,
  handlers,
) => {
  let effects = matchEffects(handlers)
  {
    id,
    eventKind: GainsEffect,
    match: {effectId: effects.keys},
    updateState: ({state, event, world}) =>
      switch effects.get(event.effectId) {
      | None => state
      | Some(reduce) =>
        let target = {
          id: world.actor(event.targetId).id,
          name: event.target,
          self: world.player.matches(event.targetId),
        }
        update(field, state, part => reduce(part, target))
      },
  }
}

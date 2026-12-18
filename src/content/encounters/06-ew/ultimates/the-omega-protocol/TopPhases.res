open EncounterDefinition
open! TopState

let castEntries = [("7B40", P2), ("8014", Sigma), ("8015", Omega)]
let casts = matchAbility(castEntries)
let impacts = matchAbility(
  castEntries->Array.concat([("7B13", P3), ("7B47", P4), ("7B7C", Delta), ("7F72", P6)]),
)

let order = phase =>
  switch phase {
  | P1 => 1
  | P2 => 2
  | P3 => 3
  | P4 => 4
  | Delta => 5
  | Sigma => 6
  | Omega => 7
  | P6 => 8
  }

// Allow mid-fight joins without a phase anchor, but never deliver after a later phase is known.
let notPast = (current, last) => order(current) <= order(last)
let through = phase => ({state}: context) => notPast(state.phase, phase)

let enterDynamis = (state: state, phase) => {
  let next = {...initialDynamis(), deltaTethers: state.dynamis.deltaTethers}
  if state.phase != Sigma || phase != Omega {
    next
  } else {
    // Omega clones may spawn before the phase transition, and later weapon updates omit their identity.
    {...next, clones: state.dynamis.clones, weapons: state.dynamis.weapons}
  }
}

let castId = "phase-cast"
let impactId = "phase-effect"
let onChange: taskCancellation = {triggerId: Many([castId, impactId])}

let transition = (id, eventKind, phases: matchTable<phase>) => {
  // Only a forward transition may cancel pending work. Hits can repeat or follow a missed cast.
  let advances = ({event, state}: context) =>
    phases.get(event.abilityId)->Option.mapOr(false, next => order(next) > order(state.phase))
  let advance = ({event, state}: context) => {
    let phase = phases.get(event.abilityId)->Option.getOrThrow
    {
      ...state,
      phase,
      dynamis: enterDynamis(state, phase),
      helloWorld: {...state.helloWorld, monitors: []},
    }
  }
  bindAbility({
    id,
    eventKind,
    match: {abilityId: Many(phases.keys)},
    condition: advances,
    updateState: advance,
  })
}

let rules = [transition(castId, StartsUsing, casts), transition(impactId, ActionEffect, impacts)]

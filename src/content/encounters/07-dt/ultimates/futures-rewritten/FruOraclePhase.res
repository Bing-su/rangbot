open EncounterDefinition
open! FruState

// Signals are unique to their mechanic. The hits also admit a late join.
let phases = matchAbility([
  ("9D49", Relativity),
  ("9D4A", Relativity),
  ("9D4D", Apocalypse),
  ("9D68", Apocalypse),
  ("9D36", Darklit),
  ("9D6D", Darklit),
  ("9D6A", Crystallize),
  ("9D28", Done),
  ("9D72", Done),
])
let order = phase =>
  switch phase {
  | Relativity => 0
  | Apocalypse => 1
  | Darklit => 2
  | Crystallize => 3
  | Done => 4
  }
let current = (state: state) => state.oracle->Null.toOption
let personalReminder = (phase, context: EffectReminder.context<state>) =>
  current(context.state) == Some(phase) && EffectReminder.isTarget(context)

let advancesOracle = ({event, state}: context) =>
  if event.abilityId == "9D28" && current(state) != Some(Crystallize) {
    false
  } else {
    switch (phases.get(event.abilityId), current(state)) {
    | (Some(phase), Some(previous)) => order(phase) > order(previous)
    | (Some(_), None) => true
    | _ => false
    }
  }
let observeOracle = ({event, state}: context) => {
  ...state,
  oracle: phases.get(event.abilityId)->Option.orElse(current(state))->Null.fromOption,
}

let phaseHit = bindExecution({
  id: "oracle-phase-hit",
  eventKind: ActionExecution,
  match: {
    abilityId: Many(["9D49", "9D4A", "9D4D", "9D68", "9D36", "9D6D", "9D6A", "9D72", "9D28"]),
  },
  condition: advancesOracle,
  updateState: observeOracle,
})
let endOracleMechanic = {triggerId: Many(["oracle-phase-cast", "oracle-phase-hit"])}

let rules = [
  bindAbility({
    id: "oracle-phase-cast",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9D49", "9D4A", "9D4D", "9D68", "9D36", "9D6D", "9D6A", "9D72"])},
    condition: advancesOracle,
    updateState: observeOracle,
  }),
  phaseHit,
]

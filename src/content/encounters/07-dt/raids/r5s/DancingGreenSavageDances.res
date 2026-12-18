open EncounterDefinition
module Fight = DancingGreenSavageState
module Compass = CompassGeometry
type state = Fight.state
type context = Fight.context
type cleave = Fight.cleave
let boss = Fight.boss
let info = {severity: Info}

let cardinals = CompassGeometry.cardinals
let feverDirections = Map.fromArray([("A70A", "N"), ("A70B", "S"), ("A70C", "W"), ("A70D", "E")])
let isBoss = (cleave: cleave) => cleave.id == "A724" || cleave.id == "A725"
let bossSafe = (cleave: cleave) => cleave.id == "A725" ? "E" : "W"

let observeHustle = ({state, event}: context) => {
  // Back-up Dance also precedes Hustle during the first Frogtourage.
  let wave = event.abilityId == "A770" ? 0 : 3
  switch state.hustleWave->Null.toOption {
  | None if event.abilityId == "A778" => state
  | Some(current) if current >= wave => state
  | _ => {...state, hustleWave: Null.make(wave), hustle: []}
  }
}

let cloneSafe = (cleave: cleave) =>
  switch cleave.heading {
  | Compass.Blank(_) => []
  | Compass.Measured(heading) =>
    let left = cleave.id == "A776"
    let adjusted = Float.mod(heading +. (left ? -1.0 : 1.0) *. Compass.pi /. 8.0, Compass.pi)
    let facing = Float.toInt(
      Float.mod(Math.round(2.0 -. adjusted *. 2.0 /. Compass.pi) +. 4.0, 4.0),
    )
    [facing, mod(facing + (left ? 1 : 3), 4)]->Array.filterMap(index => cardinals->Array.get(index))
  }

let hustleSafe = (cleaves: array<cleave>, wave) => {
  let boss = cleaves->Array.find(isBoss)
  if wave == 2 {
    boss->Option.map(bossSafe)
  } else {
    let clones = cleaves->Array.filter(cleave => !isBoss(cleave))
    switch (clones->Array.get(0), clones->Array.get(1)) {
    | (Some(first), Some(second)) =>
      let other = cloneSafe(second)
      let shared = cloneSafe(first)->Array.filter(direction => other->Array.includes(direction))
      if wave < 2 {
        shared->Array.get(0)
      } else {
        switch (boss, shared->Array.get(shared->Array.length - 1)) {
        | (Some(boss), Some(center)) if center == "N" || center == "S" =>
          Some(center ++ center ++ bossSafe(boss))
        | _ => None
        }
      }
    | _ => None
    }
  }
}

let rememberFever = ({state, event}: context) =>
  switch feverDirections->Map.get(event.abilityId) {
  | Some(direction) => {...state, fever: state.fever->Array.concat([direction])}
  | None => state
  }

let warnDance = ({state, event}: context): decision<state> => {
  let durationMs = event.abilityId == "A76A" ? 23000.0 : 18000.0
  let next = {...state, fever: []}
  if state.fever->Array.length != 8 {
    {
      state: next,
      diagnostic: InsufficientEvidence,
      alerts: [authoredAlert("unknown", ~options={...info, durationMs})],
    }
  } else {
    let values =
      state.fever
      ->Array.mapWithIndex((dir, index) => ("d" ++ Int.toString(index + 1), dir))
      ->Dict.fromArray
    {state: next, alerts: [authoredAlert("dance", ~options={...info, durationMs, values})]}
  }
}

let unknownHustle = ({state, world}: context) =>
  state.hustleWave->Null.toOption->Option.isNone && world.combatStart()->Option.isNone

let warnHustle = ({state, event, world}: context): decision<state> => {
  let initial = world.combatStart()->Option.isNone ? None : Some(0)
  let wave = switch state.hustleWave->Null.toOption {
  | Some(wave) => Some(wave)
  | None => initial
  }
  switch wave {
  | None => {diagnostic: InsufficientEvidence}
  | Some(wave) =>
    switch [2, 2, 1, 3]->Array.get(wave) {
    | None => {}
    | Some(expected) =>
      let cleave: cleave = {
        id: event.abilityId,
        heading: event.heading->Option.getOr(Compass.Blank("")),
      }
      let cleaves = state.hustle->Array.concat([cleave])
      if cleaves->Array.length < expected {
        {state: {...state, hustle: cleaves, hustleWave: Null.make(wave)}}
      } else {
        let next = {...state, hustle: [], hustleWave: Null.make(wave + 1)}
        switch hustleSafe(cleaves, wave) {
        | Some(dir) => {
            state: next,
            alerts: [authoredAlert("direction", ~options={...info, values: dict{"dir": dir}})],
          }
        | None => {
            state: next,
            diagnostic: InsufficientEvidence,
            alerts: [authoredAlert("unknown", ~options=info)],
          }
        }
      }
    }
  }
}

let rules = [
  bindAbility({
    id: "fever-collect",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A70A", "A70B", "A70C", "A70D"]), source: "Frogtourage"},
    updateState: rememberFever,
  }),
  bindAbility({
    id: "lets-dance",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A76A", "A390"]), source: boss},
    postRun: warnDance,
  }),
  bindAbility({
    id: "hustle-phase-cast",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A770", "A778"]), source: boss},
    updateState: observeHustle,
  }),
  bindAbility({
    id: "hustle-phase-action",
    eventKind: ActionEffect,
    match: {abilityId: Many(["A770", "A778"]), source: boss},
    updateState: observeHustle,
  }),
  bindAbility({
    id: "hustle-unknown",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A724", "A725", "A775", "A776"])},
    condition: unknownHustle,
    suppressMs: Fixed(3000.0),
    alert: authoredAlert("unknown", ~options={severity: Info}),
  }),
  bindAbility({
    id: "hustle",
    eventKind: StartsUsing,
    match: {abilityId: Many(["A724", "A725", "A775", "A776"])},
    postRun: warnHustle,
  }),
]

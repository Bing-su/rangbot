open EncounterDefinition
module Fight = R5sState
module Compass = CompassGeometry
type cleave = {id: string, heading: Compass.logCoordinate}
type hustle = {cleaves: array<cleave>, wave: Null.t<int>}
type context = Mechanic.context<hustle, Fight.event>
let emptyHustle = () => {cleaves: [], wave: Null.null}
let boss = Fight.boss

let cardinals = CompassGeometry.cardinals
let hustleAbilities = Many(["A724", "A725", "A775", "A776"])
let feverDirections = matchAbility([("A70A", "N"), ("A70B", "S"), ("A70C", "W"), ("A70D", "E")])
let isBoss = (cleave: cleave) => cleave.id == "A724" || cleave.id == "A725"
let bossSafe = (cleave: cleave) => cleave.id == "A725" ? "E" : "W"

let observeHustle = ({localState, event}: context) => {
  // Back-up Dance also precedes Hustle during the first Frogtourage.
  let wave = event.abilityId == "A770" ? 0 : 3
  switch localState.wave->Null.toOption {
  | None if event.abilityId == "A778" => localState
  | Some(current) if current >= wave => localState
  | _ => {wave: Null.make(wave), cleaves: []}
  }
}

let cloneSafe = (cleave: cleave) =>
  switch cleave.heading {
  | Compass.Blank(_) => []
  | Compass.Measured(heading) =>
    let left = cleave.id == "A776"
    let adjusted = Float.mod(
      heading +. (left ? -1.0 : 1.0) *. Math.Constants.pi /. 8.0,
      Math.Constants.pi,
    )
    let facing = Float.toInt(
      Float.mod(Math.round(2.0 -. adjusted *. 2.0 /. Math.Constants.pi) +. 4.0, 4.0),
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

type dance = {directions: array<string>}
type danceContext = Mechanic.context<dance, Fight.event>
let emptyDance = () => {directions: []}
let rememberFever = ({localState, event}: danceContext) => {
  let direction = feverDirections.require(event.abilityId)
  {directions: localState.directions->Array.concat([direction])}
}

let warnDance = ({localState, event}: danceContext): Mechanic.decision<dance> => {
  let durationMs = event.abilityId == "A76A" ? 23000.0 : 18000.0
  if localState.directions->Array.length != 8 {
    {
      localState: emptyDance(),
      diagnostic: InsufficientEvidence,
      alerts: [authoredAlert("unknown", ~options={...info, durationMs})],
    }
  } else {
    let values =
      localState.directions
      ->Array.mapWithIndex((dir, index) => ("d" ++ Int.toString(index + 1), dir))
      ->Dict.fromArray
    {
      localState: emptyDance(),
      alerts: [authoredAlert("dance", ~options={...info, durationMs, values})],
    }
  }
}

let unknownHustle = ({localState, world}: context) =>
  localState.wave->Null.toOption->Option.isNone && world.combatStart()->Option.isNone

let warnHustle = ({localState, event, world}: context): Mechanic.decision<hustle> => {
  let initial = world.combatStart()->Option.isNone ? None : Some(0)
  let wave = switch localState.wave->Null.toOption {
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
      let cleaves = localState.cleaves->Array.concat([cleave])
      if cleaves->Array.length < expected {
        {localState: {cleaves, wave: Null.make(wave)}}
      } else {
        let next: hustle = {cleaves: [], wave: Null.make(wave + 1)}
        switch hustleSafe(cleaves, wave) {
        | Some(dir) => {
            localState: next,
            alerts: [authoredAlert("direction", ~options={...info, values: dict{"dir": dir}})],
          }
        | None => {
            localState: next,
            diagnostic: InsufficientEvidence,
            alerts: [authoredAlert("unknown", ~options=info)],
          }
        }
      }
    }
  }
}

let phaseSignals = Many(["A770", "A778"])
let rules = [
  Mechanic.make(
    ~id="lets-dance",
    ~initial=emptyDance,
    [
      Mechanic.cast({
        match: {abilityId: Many(feverDirections.keys), source: "Frogtourage"},
        collect: rememberFever,
      }),
      Mechanic.cast({
        match: {abilityId: Many(["A76A", "A390"]), source: boss},
        postRun: warnDance,
      }),
    ],
  ),
  Mechanic.make(
    ~id="hustle",
    ~initial=emptyHustle,
    [
      Mechanic.cast({match: {abilityId: phaseSignals, source: boss}, collect: observeHustle}),
      Mechanic.execution({match: {abilityId: phaseSignals, source: boss}, collect: observeHustle}),
      Mechanic.cast({
        id: "hustle-unknown",
        match: {abilityId: hustleAbilities},
        condition: unknownHustle,
        suppressMs: 3000.0,
        alert: authoredAlert("unknown", ~options=info),
      }),
      Mechanic.cast({match: {abilityId: hustleAbilities}, postRun: warnHustle}),
    ],
  ),
]

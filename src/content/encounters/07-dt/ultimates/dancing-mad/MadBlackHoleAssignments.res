open EncounterDefinition
open MadState
module Rules = MadRules

type assignment = Keep | Pass | Take(int) | Prepare(int) | TakeBoth | PrepareBoth
type playerAssignment = {line: int, dps: bool, accretion: option<bool>}

let clockwiseHoles = (directions, kefkaSide: Null.t<string>) => {
  let first =
    kefkaSide
    ->Null.toOption
    ->Option.mapOr(0, side => {
      let octant = directions8->Array.indexOf(side)
      mod(Float.toInt(Math.round(Int.toFloat(octant) /. 2.0)), 4)
    })
  cardinals
  ->Array.slice(~start=first, ~end=4)
  ->Array.concat(cardinals->Array.slice(~start=0, ~end=first))
  ->Array.filter(dir => directions->Set.has(dir))
}

let singleOrPair = (round, {line, dps, accretion}: playerAssignment, strategy) =>
  switch round {
  | 10 => line == 3 && dps == (strategy != "dsa") ? Some(Take(1)) : None
  | 9 if line != 3 => None
  | 9 if strategy == "modified" => dps ? None : Some(TakeBoth)
  | 9 => Some(Take(dps ? 1 : 2))
  | _ if line != 1 || accretion != Some(false) => None
  | 2 if strategy == "modified" => dps ? Some(TakeBoth) : None
  | 2 => Some(Take(dps ? 1 : 2))
  | _ if dps == (strategy == "dsa") => Some(Take(1))
  | _ => strategy == "modified" ? Some(PrepareBoth) : Some(Prepare(dps ? 1 : 2))
  }

let handoff = (round, {line, dps, accretion}: playerAssignment, swapDps) => {
  let firstRound = round <= 5 ? 3 : 6
  let holdingLine = firstRound == 3 ? 1 : 2
  let swapping = dps == swapDps
  let slot = dps ? 1 : 2
  if line == holdingLine {
    switch accretion {
    | None => None
    | Some(accretion) if round == firstRound => Some(Take(accretion ? 3 : slot))
    | Some(accretion) if accretion || (round == firstRound + 1 && !swapping) => Some(Keep)
    | Some(_) => (round == firstRound + 1) == swapping ? Some(Pass) : None
    }
  } else if line != holdingLine + 1 || (firstRound == 3 && accretion != Some(false)) {
    None
  } else if round == firstRound {
    swapping ? Some(Prepare(slot)) : None
  } else if round == firstRound + 1 {
    Some(swapping ? Take(slot) : Prepare(slot))
  } else {
    Some(swapping ? Keep : Take(slot))
  }
}
let nextPair = (first, side) =>
  switch (first, side->Null.toOption) {
  | (Some(first), Some(_)) =>
    let index = cardinals->Array.indexOf(first)
    switch (cardinals->Array.get(mod(index + 2, 4)), cardinals->Array.get(mod(index + 3, 4))) {
    | (Some(opposite), Some(next)) => clockwiseHoles(Set.fromArray([opposite, next]), side)
    | _ => []
    }
  | _ => []
  }
let assignmentAlert = (assignment, round, directions, side, mode) => {
  let prepare = switch assignment {
  | Prepare(_) | PrepareBoth => true
  | _ => false
  }
  let severity = prepare || assignment == Keep ? Info : Alert
  let options: calloutOptions = {severity: severity}
  let count = Rules.numeric(round)
  let available = round == 1 && prepare ? nextPair(directions->Array.get(0), side) : directions
  let announce = (key, values) => Some(
    withValues(authoredAlert("blackHole." ++ key, ~options), values),
  )
  switch assignment {
  | Keep => announce("keep", dict{"round": count})
  | Pass => announce("pass", dict{"round": count})
  | Take(slot) | Prepare(slot) =>
    let key = prepare ? "prepare" : "take"
    if mode == "clock" {
      announce(key ++ "Clock", dict{"round": count, "slot": Rules.numeric(slot)})
    } else {
      switch available->Array.get(slot - 1) {
      | Some(dir) if side->Null.toOption->Option.isSome || round == 1 && !prepare || round == 10 =>
        announce(key, dict{"round": count, "dir": Text(dir)})
      | _ => None
      }
    }
  | TakeBoth | PrepareBoth =>
    let key = prepare ? "prepareBoth" : "takeBoth"
    if mode == "clock" {
      announce(key, dict{"round": count})
    } else {
      switch (available->Array.get(0), available->Array.get(1), side->Null.toOption) {
      | (Some(dir1), Some(dir2), Some(_)) =>
        announce(key ++ "Directions", dict{"round": count, "dir1": Text(dir1), "dir2": Text(dir2)})
      | _ => None
      }
    }
  }
}
let blackHoleAssignment = (state: state, world: Input.world, round, directions, options: options) =>
  switch (world.player.id, playerEntry(world, state.accretion.lines), world.player.role()) {
  | (Some(id), Some(line), Some(role)) if options.blackHole != "none" =>
    let seen = state.accretion.observedTargets
    let accretion = if seen->Array.includes(id) {
      Some(true)
    } else if seen->Array.length == 2 {
      Some(false)
    } else {
      None
    }
    let player = {line: line.number, dps: role == "dps", accretion}
    let assignment =
      round >= 3 && round <= 8
        ? handoff(round, player, options.blackHole != "sda")
        : singleOrPair(round, player, options.blackHole)
    assignment->Option.flatMap(assignment =>
      assignmentAlert(
        assignment,
        round,
        directions,
        state.blackHoles.kefkaSide,
        options.blackHoleTether,
      )
    )
  | _ => None
  }

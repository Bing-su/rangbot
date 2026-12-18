type element = | @as("earth") Earth | @as("wind") Wind | @as("dark") Dark | @as("fire") Fire

// Only the earth column affects guidance. Contradictory evidence stays
// unresolved for the rest of the encounter, even if one sample repeats.
type pattern = Unknown | EarthFirst | WindFirst | Conflict

type state = {
  pattern: pattern,
  pyretic: bool,
  lightResistanceDown: bool,
  lightPlayers: dict<bool>,
  dooms: dict<string>,
}

let initialMeteor = () => {
  pattern: Unknown,
  pyretic: false,
  lightResistanceDown: false,
  lightPlayers: dict{},
  dooms: dict{},
}

type column = First | Second

let columnAt = x => {
  if (x > 81.0 && x < 83.0) || (x > 109.0 && x < 111.0) {
    Some(First)
  } else if (x > 89.0 && x < 91.0) || (x > 117.0 && x < 119.0) {
    Some(Second)
  } else {
    None
  }
}

let infer = (element, column) =>
  switch (element, column) {
  | (Earth | Dark, First) | (Wind | Fire, Second) => EarthFirst
  | (Wind | Fire, First) | (Earth | Dark, Second) => WindFirst
  }

let observeMeteor = (state, element, x) =>
  switch (state.pattern, columnAt(x)) {
  | (Conflict, _) | (_, None) => state
  | (Unknown, Some(column)) => {...state, pattern: infer(element, column)}
  | (known, Some(column)) if known == infer(element, column) => state
  | (EarthFirst | WindFirst, Some(_)) => {...state, pattern: Conflict}
  }

let known = pattern =>
  switch pattern {
  | EarthFirst | WindFirst => true
  | Unknown | Conflict => false
  }

let elementOf = npcId =>
  switch npcId {
  | Some("1EBF25") => Some(Wind)
  | Some("1EBF26") => Some(Dark)
  | Some("1EBF27") => Some(Earth)
  | Some("1EBF28") => Some(Fire)
  | _ => None
  }

let meteorPattern = (field, memoryNpcId, memoryNumber) =>
  RaidCollector.onMemoryAdd(~id="meteor-pattern", ~field, (state, event) =>
    switch (elementOf(memoryNpcId(event)), memoryNumber(event, "PosX")) {
    | (Some(element), Some(x)) => observeMeteor(state, element, x)
    | _ => state
    }
  )

let record = (values, id, value) => {
  let next = values->Dict.copy
  next->Dict.set(id, value)
  next
}

let gainLight = (state, target: RaidCollector.target) => {
  let lightPlayers = switch target.id {
  | Some(id) => record(state.lightPlayers, id, true)
  | None => state.lightPlayers
  }
  {...state, lightPlayers, lightResistanceDown: state.lightResistanceDown || target.self}
}

let gainDoom = (state, target: RaidCollector.target) =>
  switch target.id {
  | None => state
  | Some(id) => {...state, dooms: record(state.dooms, id, target.name)}
  }

let gainPyretic = (state, target: RaidCollector.target) =>
  target.self ? {...state, pyretic: true} : state

let meteorStatus = (field, matchEffects) =>
  RaidCollector.onGain(
    ~id="meteor-status",
    ~field,
    ~matchEffects,
    [("12A0", gainPyretic), ("1044", gainLight), ("D24", gainDoom)],
  )

type towerAssignment = FireEarth | Holy

let towerAssignment = (state, readParty, isSelf) => {
  if state.lightResistanceDown {
    Some(FireEarth)
  } else {
    let hits = state.lightPlayers->Dict.keysToArray
    // A missing self log alone cannot establish the assignment.
    switch readParty() {
    | Some(party)
      if party->Array.length == 8 &&
      hits->Array.length == 4 &&
      hits->Array.every(id => party->Array.includes(id)) &&
      party->Array.some(isSelf) =>
      Some(Holy)
    | _ => None
    }
  }
}

type positionRequest = {
  actorIds: array<string>,
  maxAgeMs: float,
  timeoutMs: float,
}

let requestPosition = (state, playerId, remainingMs) => {
  let timeoutMs = switch remainingMs {
  | Some(limit) => min(1000.0, limit)
  | None => 1000.0
  }
  switch playerId {
  | Some(id) if known(state.pattern) && timeoutMs > 0.0 =>
    Some({actorIds: [id], maxAgeMs: 100.0, timeoutMs})
  | _ => None
  }
}

type direction = | @as("in") In | @as("southIn") SouthIn

let earthDirection = (state, playerX) =>
  switch (state.pattern, playerX) {
  | (EarthFirst, Some(x)) => Some(x < 100.0 ? In : SouthIn)
  | (WindFirst, Some(x)) => Some(x < 100.0 ? SouthIn : In)
  | (Unknown | Conflict, _) | (_, None) => None
  }

let needsMissingDoomGuidance = state => !state.pyretic && state.dooms->Dict.isEmpty

type cleanseGuidance = {
  messageKey: string,
  speechKey: string,
  target1: string,
  target2: string,
  direction: option<direction>,
}

let cleanseGuidance = (state, playerX) => {
  let players = state.dooms->Dict.valuesToArray
  switch players->Array.length {
  | 0 => None
  | count =>
    let countKey = switch count {
    | 1 => "One"
    | 2 => "Two"
    | _ => "Many"
    }
    let direction = state.pyretic ? None : earthDirection(state, playerX)
    let avoidance = switch (state.pyretic, direction) {
    | (true, _) => ""
    | (false, Some(_)) => "Avoid"
    | (false, None) => "AvoidPending"
    }
    let messageKey = "meteorCleanse" ++ countKey ++ avoidance
    Some({
      messageKey,
      speechKey: count == 2 ? messageKey ++ "Speech" : messageKey,
      target1: players->Array.get(0)->Option.getOr(""),
      target2: players->Array.get(1)->Option.getOr(""),
      direction,
    })
  }
}

let selfPortentKey = (effectId, strategy) =>
  "portent" ++ (effectId == "129E" ? "Wind" : "Dark") ++ strategy

let baitPortentKey = (state, strategy) =>
  "portent" ++ (state.pyretic ? "Fire" : "Earth") ++ strategy

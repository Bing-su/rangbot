open EncounterDefinition
module Data = WindurstState

type state = Data.state
type castLocation = {sourceId: string, x: float, y: float, heading: float}
type extra = {event: castLocation, state: state}
type puddleLocation = {direction: Data.puddle, x: float, y: float}

let puddles = [
  {direction: Data.N, x: -820.0, y: -835.0},
  {direction: Data.NE, x: -807.0, y: -828.0},
  {direction: Data.SE, x: -807.0, y: -813.0},
  {direction: Data.S, x: -820.0, y: -805.0},
  {direction: Data.SW, x: -833.0, y: -813.0},
  {direction: Data.NW, x: -833.0, y: -828.0},
]

let centerSpears = (first: Data.spear, second: Data.spear) => {
  let sum = Math.round(first.heading +. second.heading)
  let firstAngle = Math.abs(first.heading)
  let direction = if sum == 0.0 && firstAngle != 1.5 {
    firstAngle < 1.5 ? "N" : "S"
  } else if sum < 0.0 {
    "E"
  } else {
    "W"
  }
  authoredAlert("spearClose", ~options={...info, values: dict{"direction": direction}})
}

let spearCall = (spears: array<Data.spear>) => {
  let fallback = authoredAlert("avoidSpears", ~options=info)
  if spears->Array.length < 4 {
    fallback
  } else {
    let middle = spears->Array.filter(spear => spear.x == 0.0 && spear.y == 360.0)
    switch (middle->Array.get(0), middle->Array.get(1)) {
    | (Some(first), Some(second)) => centerSpears(first, second)
    | (Some(_), None) => fallback
    | _ =>
      switch spears->Array.find(spear => spear.x == 0.0 && spear.y < 345.0) {
      | None => fallback
      | Some(spear) =>
        let key = spear.heading > 0.0 ? "spearClockwise" : "spearCounterclockwise"
        authoredAlert(key, ~options=info)
      }
    }
  }
}

let earthboundCall = (observations: array<Data.puddle>) => {
  let seen = direction => observations->Array.includes(direction)
  let key = if seen(Data.N) && seen(Data.S) {
    "explosionWest"
  } else if seen(Data.NE) && seen(Data.SW) {
    "explosionSoutheast"
  } else if seen(Data.NW) && seen(Data.SE) {
    "explosionNortheast"
  } else {
    "avoidExplosions"
  }
  authoredAlert(key, ~options=info)
}

let safePair = (observations: array<Data.puddle>) => {
  let seen = Set.fromArray(observations)
  switch seen->Set.size {
  | 4 =>
    puddles
    ->Array.filter(position => !(seen->Set.has(position.direction)))
    ->Array.map(position => Data.puddleKey(position.direction))
  | 2 if seen->Set.has(Data.N) && seen->Set.has(Data.S) => ["E", "W"]
  | 2 if seen->Set.has(Data.NE) && seen->Set.has(Data.SW) => ["NW", "SE"]
  | 2 if seen->Set.has(Data.SE) && seen->Set.has(Data.NW) => ["SW", "NE"]
  | _ => []
  }
}

let eternityCall = (observations: array<Data.puddle>) => {
  let fallback = authoredAlert("avoidExplosions", ~options=info)
  if observations->Array.includes(Data.Unknown) {
    fallback
  } else {
    let safe = safePair(observations)
    switch (safe->Array.get(0), safe->Array.get(1)) {
    | (Some(first), Some(second)) =>
      authoredAlert(
        "explosionPair",
        ~options={...info, values: dict{"first": first, "second": second}},
      )
    | _ => fallback
    }
  }
}

let spearCast: castMatch = {abilityId: One("C3DF"), source: Data.alexander}
let explosionCast: castMatch = {abilityId: One("C490"), source: Data.promathia}
let wheelBastion: executionMatch = {abilityId: Many(["C491", "C492"]), source: Data.promathia}
let blessing: executionMatch = {abilityId: Many(["C496", "C497"]), source: Data.promathia}
let penance: executionMatch = {abilityId: One("C49C"), source: "Link Of Promathia"}

let collectSpear = ({event, state}: extra) => {
  if state.spears->Array.some(spear => spear.sourceId == event.sourceId) {
    state
  } else {
    let spear: Data.spear = {
      sourceId: event.sourceId,
      x: Math.round(event.x),
      y: Math.round(event.y),
      heading: event.heading,
    }
    {...state, spears: state.spears->Array.concat([spear])}
  }
}

let collectPuddle = ({event, state}: extra) => {
  let x = Math.round(event.x)
  let y = Math.round(event.y)
  let direction =
    puddles
    ->Array.find(position => position.x == x && position.y == y)
    ->Option.mapOr(Data.Unknown, position => position.direction)
  {...state, puddles: state.puddles->Array.concat([direction])}
}

let malevolentBlessing = ({state, event}: Data.castContext): decision<state> => {
  let safe = event.abilityId == "C497" ? Data.Right : Data.Left
  let alerts = if state.wheelBastionActive {
    []
  } else {
    [authoredAlert(safe == Data.Right ? "global.goRight" : "global.goLeft")]
  }
  {state: {...state, blessingSafe: Null.make(safe)}, alerts}
}

let wheelCue = ({state, event}: Data.castContext): decision<state> => {
  let isWheel = event.abilityId == "C491"
  let key = if state.penanceActive {
    isWheel ? "wheelLasers" : "bastionLasers"
  } else {
    switch state.blessingSafe->Null.toOption {
    | Some(Left) => isWheel ? "wheelLeft" : "bastionLeft"
    | Some(Right) => isWheel ? "wheelRight" : "bastionRight"
    | None => isWheel ? "wheel" : "bastion"
    }
  }
  {alerts: [authoredAlert(key)]}
}

let intermission = ({state}: Data.context) => {...state, seenIntermission: true}

let rules = [
  bindCastExtra({
    id: "divine-spear-collect",
    eventKind: StartsUsingExtra,
    match: {id: One("C3DF")},
    updateState: collectSpear,
  }),
  bindAbility({
    id: "divine-spear",
    eventKind: StartsUsing,
    match: spearCast,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    postRun: ({state}: Data.context) => {alerts: [spearCall(state.spears)]},
  }),
  bindAbility({
    id: "divine-spear-cleanup",
    eventKind: StartsUsing,
    match: spearCast,
    delayMs: Fixed(10000.0),
    postRun: ({state}: Data.context) => {state: {...state, spears: []}},
  }),
  bindAbility({
    id: "wheel-bastion-start",
    eventKind: StartsUsing,
    match: asCastMatch(wheelBastion),
    updateState: ({state}: Data.context) => {...state, wheelBastionActive: true},
  }),
  bindExecution({
    id: "wheel-bastion-end",
    eventKind: ActionExecution,
    match: {abilityId: Many(["C493", "C494"]), source: Data.promathia},
    updateState: ({state}: Data.context) => {
      ...state,
      wheelBastionActive: false,
      blessingSafe: Null.null,
    },
  }),
  bindAbility({
    id: "penance-start",
    eventKind: StartsUsing,
    match: asCastMatch(penance),
    suppressMs: Fixed(5000.0),
    updateState: ({state}: Data.context) => {...state, penanceActive: true},
  }),
  bindExecution({
    id: "penance-end",
    eventKind: ActionExecution,
    match: penance,
    delayMs: Fixed(5000.0),
    suppressMs: Fixed(5000.0),
    task: {cancelOn: {triggerId: One("penance-start")}},
    postRun: ({state}: Data.context) => {state: {...state, penanceActive: false}},
  }),
  bindAbility({
    id: "malevolent-blessing",
    eventKind: StartsUsing,
    match: asCastMatch(blessing),
    postRun: malevolentBlessing,
  }),
  bindExecution({
    id: "malevolent-blessing-end",
    eventKind: ActionExecution,
    match: blessing,
    delayMs: Fixed(5000.0),
    task: {cancelOn: {triggerId: Many(["malevolent-blessing", "wheel-bastion-end"])}},
    postRun: ({state}: Data.context) => {state: {...state, blessingSafe: Null.null}},
  }),
  bindExecution({
    id: "wheel-bastion",
    eventKind: ActionExecution,
    match: wheelBastion,
    delayMs: Fixed(6000.0),
    task: {cancelOn: {triggerId: One("wheel-bastion-end")}},
    postRun: wheelCue,
  }),
  bindAbility({
    id: "deadly-rebirth",
    eventKind: StartsUsing,
    match: {abilityId: One("C4AB"), source: Data.promathia},
    updateState: intermission,
    alert: authoredAlert("deadlyRebirth"),
  }),
  bindExecution({
    id: "deadly-rebirth-recovery",
    eventKind: ActionExecution,
    match: {abilityId: One("C4AB"), source: Data.promathia},
    updateState: intermission,
  }),
  bindAbility({
    id: "explosion-pattern",
    eventKind: StartsUsing,
    match: {abilityId: Many(["C48E", "C49D"]), source: Data.promathia},
    updateState: ({event, state}: Data.castContext) => {
      ...state,
      earthbound: event.abilityId == "C49D",
    },
  }),
  bindCastExtra({
    id: "explosion-collect",
    eventKind: StartsUsingExtra,
    match: {id: One("C490")},
    updateState: collectPuddle,
  }),
  bindAbility({
    id: "eternity-explosion",
    eventKind: StartsUsing,
    match: explosionCast,
    condition: ({state}: Data.context) => !state.earthbound,
    delayMs: Computed(
      ({state}: Data.context) =>
        state.seenIntermission && state.explosionWave != 0 ? 1600.0 : 500.0,
    ),
    suppressMs: Fixed(1000.0),
    postRun: ({state}: Data.context) => {
      state: {
        ...state,
        puddles: [],
        explosionWave: state.seenIntermission ? mod(state.explosionWave + 1, 3) : 0,
      },
      alerts: [eternityCall(state.puddles)],
    },
  }),
  bindAbility({
    id: "earthbound-explosion",
    eventKind: StartsUsing,
    match: explosionCast,
    condition: ({state}: Data.context) => state.earthbound,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(2000.0),
    postRun: ({state}: Data.context) => {
      state: {...state, puddles: []},
      alerts: [earthboundCall(state.puddles)],
    },
  }),
]

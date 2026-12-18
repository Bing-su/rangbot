open EncounterDefinition
module Data = ZodiarkState

type rotation = {locations: array<string>, steps: int}
type corner = {
  location: string,
  dir: string,
  sides: array<Data.cardinal>,
  leanByAxis: (string, string),
}
type snakeLean = {west: (string, string), east: (string, string)}
type axis = EastWest | NorthSouth

// Locations are in clockwise order around the platform, including each snake's outside lane.
let behemoths = ["09", "0A", "0C", "0B"]
let birds = ["15", "16", "18", "17"]
let snakes = ["0D", "0E", "13", "14", "10", "0F", "12", "11"]
let animals = behemoths->Array.concat(birds)->Array.concat(snakes)
let corners = [
  {location: "15", dir: "NW", sides: [Data.N, Data.W], leanByAxis: ("SW", "NE")},
  {location: "16", dir: "NE", sides: [Data.N, Data.E], leanByAxis: ("SE", "NW")},
  {location: "17", dir: "SW", sides: [Data.S, Data.W], leanByAxis: ("NW", "SE")},
  {location: "18", dir: "SE", sides: [Data.S, Data.E], leanByAxis: ("NE", "SW")},
]
let snakeLanes = (side: Data.cardinal) =>
  switch side {
  | N => ["11", "13"]
  | S => ["12", "14"]
  | W => ["0D", "0F"]
  | E => ["0E", "10"]
  }

// The first recorded outside lane takes priority when two lanes are lit.
let affectedSides = [Data.N, Data.S, Data.W, Data.E]
let leanForSnake = (side: Data.cardinal): snakeLean =>
  switch side {
  | N => {west: ("SW", "ESE"), east: ("SE", "WSW")}
  | S => {west: ("WNW", "NE"), east: ("ENE", "NW")}
  | W => {west: ("SSE", "NE"), east: ("SE", "NNE")}
  | E => {west: ("SW", "NNW"), east: ("SSW", "NW")}
  }
let axisLean = ((first, second), axis) => axis == EastWest ? first : second

let rotatedAnimals = (locations, clockwise) => {
  let turn = clockwise ? 1 : -1
  let groups: array<rotation> = [
    {locations: behemoths, steps: turn},
    {locations: birds, steps: turn},
    {locations: snakes, steps: 2 * turn},
  ]
  let rotated = Set.make()
  groups->Array.forEach(group => {
    let size = group.locations->Array.length
    locations->Array.forEach(id => {
      group.locations
      ->Array.indexOfOpt(id)
      ->Option.forEach(
        index => {
          let next = mod(index + group.steps + size, size)
          group.locations
          ->Array.get(next)
          ->Option.forEach(location => rotated->Set.add(location)->ignore)
        },
      )
    })
  })
  rotated
}

let hitsOutside = (locations, side) =>
  snakeLanes(side)->Array.some(location => locations->Set.has(location))

let snakeLanesCall = (locations, sigil) => {
  let key = if hitsOutside(locations, Data.N) {
    Some("insideNorth")
  } else if hitsOutside(locations, Data.S) {
    Some("outsideNorth")
  } else {
    switch sigil {
    | Some(Data.W) if hitsOutside(locations, Data.W) => Some("insideWest")
    | Some(Data.W) if hitsOutside(locations, Data.E) => Some("outsideWest")
    | Some(Data.E) if hitsOutside(locations, Data.W) => Some("outsideEast")
    | Some(Data.E) if hitsOutside(locations, Data.E) => Some("insideEast")
    | _ => None
    }
  }
  key->Option.map(key => authoredAlert(key))
}

let birdWarning = (dir, lean, ~severity=Alert) =>
  authoredAlert("birdLean", ~options={severity, values: dict{"dir": dir, "lean": lean}})

let birdFirebarCall = (locations, sigil, axis) => {
  let bird =
    corners->Array.find(bird =>
      locations->Set.has(bird.location) &&
        sigil->Option.mapOr(true, side => bird.sides->Array.includes(side))
    )
  bird->Option.map(bird => birdWarning(bird.dir, axisLean(bird.leanByAxis, axis)))
}

let snakeFirebarCall = (locations, sigil, axis) => {
  let affected = affectedSides->Array.find(side => hitsOutside(locations, side))
  switch (affected, sigil) {
  | (Some(affected), Some(Data.W)) =>
    Some(birdWarning("NW", axisLean(leanForSnake(affected).west, axis)))
  | (Some(affected), Some(Data.E)) =>
    Some(birdWarning("NE", axisLean(leanForSnake(affected).east, axis)))
  | _ => None
  }
}

let firebarAxis = (flags, clockwise) => {
  let eastWest = clockwise ? flags == "00400020" : flags == "00020001"
  eastWest ? EastWest : NorthSouth
}

let astralFlowCall = (state: Data.state, clockwise) => {
  let locations = rotatedAnimals(state.animalLocations, clockwise)
  let sigil = state.lastSigilDir->Null.toOption
  switch (state.paradeigmaNumber, state.firebarFlags->Null.toOption) {
  | (3 | 7, _) => snakeLanesCall(locations, sigil)
  | (5, Some(flags)) => birdFirebarCall(locations, None, firebarAxis(flags, clockwise))
  | (8, Some(flags)) =>
    sigil->Option.flatMap(side =>
      birdFirebarCall(locations, Some(side), firebarAxis(flags, clockwise))
    )
  | (6, Some(flags)) => snakeFirebarCall(locations, Some(Data.W), firebarAxis(flags, clockwise))
  | (9, Some(flags)) => snakeFirebarCall(locations, sigil, firebarAxis(flags, clockwise))
  | _ => None
  }
}

let algedonCombo = (first, second) =>
  authoredAlert(
    "algedonCombo",
    ~options={severity: Info, values: dict{"first": first, "second": second}},
  )

let algedonLean = dir =>
  authoredAlert("algedonLean", ~options={severity: Info, values: dict{"dir": dir}})

let basicAlgedon = eastSafe => eastSafe ? algedonCombo("NE", "SW") : algedonCombo("NW", "SE")

let algedonCall = (state: Data.state, eastSafe) =>
  switch (state.paradeigmaNumber, state.lastSigilDir->Null.toOption) {
  | (2, _) =>
    let northeast = state.animalLocations->Array.includes("16")
    let northwest = state.animalLocations->Array.includes("15")
    switch (eastSafe, northeast, northwest) {
    | (true, true, _) => birdWarning("NE", "NE", ~severity=Info)
    | (false, _, true) => birdWarning("NW", "NW", ~severity=Info)
    | (true, _, true) => algedonCombo("NW", "SW")
    | (false, true, _) => algedonCombo("NE", "SE")
    | _ => basicAlgedon(eastSafe)
    }
  | (5, Some(Data.E)) => eastSafe ? algedonLean("NE") : algedonCombo("NE", "SE")
  | (5, Some(Data.W)) => eastSafe ? algedonCombo("NW", "SW") : algedonLean("NW")
  | _ => basicAlgedon(eastSafe)
  }

let adikiaCall = (state: Data.state) => {
  let locations = Set.fromArray(state.animalLocations)
  let key = if hitsOutside(locations, Data.S) {
    "adikiaOutsideNorth"
  } else if hitsOutside(locations, Data.N) {
    "adikiaInsideNorth"
  } else if state.seenAdikia {
    "adikia"
  } else {
    "adikiaCheckSnakes"
  }
  authoredAlert(key)
}

let rules = [
  bindExecution({
    id: "paradeigma",
    eventKind: ActionExecution,
    match: {abilityId: One("67BF"), source: Data.zodiark},
    postRun: ({state}: Data.context) => {
      let paradeigmaNumber = state.paradeigmaNumber + 1
      {
        state: {...state, paradeigmaNumber, animalLocations: [], firebarFlags: Null.null},
        alerts: paradeigmaNumber == 1 ? [authoredAlert("underQuetzalcoatl")] : [],
      }
    },
  }),
  bindMapEffect({
    id: "paradeigma-animals",
    eventKind: MapEffect,
    match: {flags: One("00200010"), location: Many(animals)},
    updateState: ({state, event}: Data.mapContext) =>
      state.animalLocations->Array.includes(event.location)
        ? state
        : {...state, animalLocations: state.animalLocations->Array.concat([event.location])},
  }),
  bindMapEffect({
    id: "paradeigma-firebar",
    eventKind: MapEffect,
    match: {location: One("05"), flags: Many(["00020001", "00400020"])},
    updateState: ({state, event}: Data.mapContext) => {
      ...state,
      firebarFlags: Null.make(event.flags),
    },
  }),
  bindAbility({
    id: "astral-flow",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6662", "6663"]), source: Data.zodiark},
    delayMs: Computed(({state}: Data.castContext) => state.paradeigmaNumber == 3 ? 0.0 : 1000.0),
    task: {cancelOn: {triggerId: One("paradeigma")}},
    postRun: ({state, event}: Data.castContext) => {
      let warning = astralFlowCall(state, event.abilityId == "6662")
      {
        state: {
          ...state,
          animalLocations: [],
          firebarFlags: Null.null,
          lastSigilDir: Null.null,
          portalRevision: state.portalRevision + 1,
        },
        alerts: warning->Option.mapOr([], cue => [cue]),
      }
    },
  }),
  bindAbility({
    id: "algedon",
    eventKind: StartsUsing,
    match: {abilityId: Many(["67EC", "67ED"]), source: Data.zodiark},
    postRun: ({state, event}: Data.castContext) => {
      state: state.paradeigmaNumber == 2 ? {...state, animalLocations: []} : state,
      alerts: [algedonCall(state, event.abilityId == "67EC")],
    },
  }),
  bindAbility({
    id: "adikia",
    eventKind: StartsUsing,
    match: {abilityId: One("63A9"), source: Data.zodiark},
    postRun: ({state}: Data.context) => {
      state: {...state, seenAdikia: true, animalLocations: []},
      alerts: [adikiaCall(state)],
    },
  }),
]

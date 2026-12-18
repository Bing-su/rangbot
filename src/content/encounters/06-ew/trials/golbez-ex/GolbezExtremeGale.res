open EncounterDefinition
module Data = GolbezExtremeState
module Compass = CompassGeometry

type state = Data.state
type sphere = Data.sphere
type actor = {id: option<string>}
type world = {actor: option<string> => actor}
type sphereCast = {
  sourceId: string,
  x?: Compass.logCoordinate,
  y?: Compass.logCoordinate,
  castTimeMs: float,
}
type observation = {state: state, event: sphereCast, world: world}
type wave = {side: string, spheres: array<sphere>, firstImpact: float}
type four = {first: string, second: string, third: string, fourth: string}

let galeIds = Many(["8458", "8459", "845A", "845B"])
let cloneDirections = matchAbility([("844F", "N"), ("8450", "E"), ("8451", "W"), ("8452", "S")])
let iceWallCorner = matchLocations([
  ("00", "NW"),
  ("01", "NE"),
  ("02", "NE"),
  ("03", "SE"),
  ("04", "SW"),
  ("05", "SE"),
  ("06", "NW"),
  ("07", "SW"),
])
let quadrants = ["NW", "NE", "SW", "SE"]
let info = {severity: Info}

let sphereSide = (x, y) => {
  if x > 113.0 {
    "E"
  } else if y > 113.0 {
    "S"
  } else if x < 87.0 {
    "W"
  } else {
    "N"
  }
}

let safeSide = (wave: wave) => {
  let horizontal = wave.side == "N" || wave.side == "S"
  let expected = Map.fromArray([
    (112.0, horizontal ? "E" : "S"),
    (102.0, "middle"),
    (87.0, horizontal ? "W" : "N"),
  ])
  wave.spheres->Array.forEach(sphere =>
    expected->Map.delete(Math.floor(horizontal ? sphere.x : sphere.y))->ignore
  )
  if expected->Map.size != 1 {
    "unknown"
  } else {
    (expected->Map.values->Iterator.next).value->Option.getOr("unknown")
  }
}

let galeRoute = (spheres: dict<sphere>) => {
  // Use the shortest cast on each side to order the four waves.
  let grouped = Map.make()
  spheres
  ->Dict.valuesToArray
  ->Array.forEach(sphere => {
    switch grouped->Map.get(sphere.side) {
    | Some(sameSide) => sameSide->Array.push(sphere)
    | None => grouped->Map.set(sphere.side, [sphere])
    }
  })
  let waves = []
  grouped->Map.forEachWithKey((spheres, side) => {
    let firstImpact = spheres->Array.map(sphere => sphere.time)->Math.minMany
    waves->Array.push({side, spheres, firstImpact})
  })
  waves->Array.sort((left, right) => Float.compare(left.firstImpact, right.firstImpact))
  waves->Array.map(safeSide)
}

let routeSteps = entries =>
  switch entries->Array.slice(~end=4) {
  | [first, second, third, fourth] => Some({first, second, third, fourth})
  | _ => None
  }

let stepValues = ({first, second, third, fourth}: four) =>
  dict{
    "first": Text(first),
    "second": Text(second),
    "third": Text(third),
    "fourth": Text(fourth),
  }

let galeCall = (dir, mechanic) =>
  switch mechanic->Null.toOption {
  | None => authoredAlert("galeDirection", ~options={values: dict{"dir": dir}})
  | Some(mechanic) =>
    authoredAlert(
      "galeDirectionStack",
      ~options={values: dict{"dir": dir, "mechanic": Data.stackKey(mechanic)}},
    )
  }

let completeGale = (state: state, spheres): decision<state> =>
  switch galeRoute(spheres)->routeSteps {
  | None => {state: {...state, spheres: Dict.make()}, diagnostic: InsufficientEvidence}
  | Some(steps) => {
      state: {
        ...state,
        spheres: Dict.make(),
        galeSafeSpots: [steps.second, steps.third, steps.fourth],
        firstStack: Null.null,
      },
      alerts: [
        galeCall(steps.first, state.firstStack),
        silentAlert("galeRoute", {...info, durationMs: 15000.0})->withValues(stepValues(steps)),
      ],
    }
  }

let collectSpheres = ({state, event, world}: observation): decision<state> => {
  let id = world.actor(Some(event.sourceId)).id
  switch (id, Compass.measured(event.x), Compass.measured(event.y)) {
  | (Some(id), Some(x), Some(y)) if !(state.spheres->Dict.has(id)) =>
    let spheres = Dict.copy(state.spheres)
    spheres->Dict.set(id, {x, y, side: sphereSide(x, y), time: event.castTimeMs})
    if spheres->Dict.keysToArray->Array.length < 16 {
      {state: {...state, spheres}}
    } else {
      completeGale(state, spheres)
    }
  | _ => {}
  }
}

let arcticCall = (spot, next, safe) => {
  switch spot {
  | "W" | "E" =>
    let edge = spot == "W" ? ["NW", "SW"] : ["NE", "SE"]
    edge
    ->Array.find(corner => safe->Array.includes(corner))
    ->Option.map(corner => authoredAlert("global.direction." ++ corner))
  | "middle" if next == "N" || next == "S" =>
    quadrants
    ->Array.find(corner => corner->String.startsWith(next) && safe->Array.includes(corner))
    ->Option.map(lean => authoredAlert("galeMiddleLean", ~options={values: dict{"lean": lean}}))
  | _ => None
  }
}

let followup = ({state}: Data.context): decision<state> =>
  switch state.galeSafeSpots->Array.get(0) {
  | None => {}
  | Some(spot) =>
    let remaining = state.galeSafeSpots->Array.slice(~start=1)
    let last = remaining->Array.length == 0
    let arctic = if remaining->Array.length == 2 {
      arcticCall(spot, remaining->Array.get(0)->Option.getOr("unknown"), state.arcticSafe)
    } else {
      None
    }
    let cue = switch arctic {
    | Some(cue) => cue
    | None => galeCall(spot, last ? state.secondStack : Null.null)
    }
    {
      state: {
        ...state,
        galeSafeSpots: remaining,
        secondStack: last ? Null.null : state.secondStack,
      },
      alerts: [cue],
    }
  }

let arctic = ({state, event}: Data.mapContext): decision<state> => {
  if state.arcticSlots->Array.includes(event.location) {
    {}
  } else {
    let slots = state.arcticSlots->Array.concat([event.location])
    if slots->Array.length < 2 {
      {state: {...state, arcticSlots: slots, arcticSafe: []}}
    } else {
      let round = state.arcticRound + 1
      let unsafe = slots->Array.filterMap(iceWallCorner.get)->Set.fromArray
      let arcticSafe = quadrants->Array.filter(corner => !(unsafe->Set.has(corner)))
      let next = {...state, arcticRound: round, arcticSafe, arcticSlots: []}
      switch state.meteor->Null.toOption {
      | Some(meteor) if round == 2 && arcticSafe->Array.length == 2 =>
        let safe = meteor == "NW" ? ["NE", "SW"] : ["NW", "SE"]
        let choices = arcticSafe->Array.filter(corner => safe->Array.includes(corner))
        let alerts = switch choices {
        | [dir] => [authoredAlert("terrastormGroups", ~options={values: dict{"dir": dir}})]
        | _ => []
        }
        {state: {...next, meteor: Null.null}, alerts}
      | _ => {state: next}
      }
    }
  }
}

let clones = ({state, event}: Data.castContext): decision<state> => {
  switch cloneDirections.get(event.abilityId) {
  | Some(direction) if !(state.clones->Array.includes(direction)) =>
    let clones = state.clones->Array.concat([direction])
    let alerts =
      clones
      ->routeSteps
      ->Option.mapOr([], steps => [
        authoredAlert("cloneOrder", ~options=info)->withValues(stepValues(steps)),
      ])
    {state: {...state, clones}, alerts}
  | _ => {}
  }
}

let rules = [
  bindAbility({
    id: "gale-cycle",
    eventKind: StartsUsing,
    match: {abilityId: One("844D"), source: Data.boss},
    updateState: ({state}: Data.context) => {
      ...state,
      spheres: Dict.make(),
      clones: [],
      galeSafeSpots: [],
    },
  }),
  bindAbility({
    id: "gale-stack-type",
    eventKind: StartsUsing,
    match: {abilityId: Many(["845C", "845D"]), source: Data.boss},
    suppressMs: Fixed(30000.0),
    updateState: ({state, event}: Data.castContext) => {
      let healerFirst = event.abilityId == "845D"
      {
        ...state,
        firstStack: Null.make(healerFirst ? Data.Healer : Data.Partner),
        secondStack: Null.make(healerFirst ? Data.Partner : Data.Healer),
      }
    },
  }),
  bindAbility({
    id: "gale-clones",
    eventKind: ActionEffect,
    match: {abilityId: Many(cloneDirections.keys), source: "Golbez's Shadow"},
    postRun: clones,
  }),
  bindMapEffect({
    id: "terrastorm",
    eventKind: MapEffect,
    match: {location: Many(["08", "09"]), flags: One("00010004")},
    postRun: ({state, event}: Data.mapContext) => {
      let count = state.terrastormCount + 1
      let northwest = event.location == "08"
      let meteor = northwest ? "NW" : "NE"
      {
        state: {...state, terrastormCount: count, meteor: Null.make(meteor)},
        alerts: count == 2 ? [] : [authoredAlert(northwest ? "neSw" : "nwSe")],
      }
    },
  }),
  bindAbility({
    id: "gale-spheres",
    eventKind: StartsUsing,
    match: {abilityId: galeIds, source: "Gale Sphere"},
    postRun: collectSpheres,
  }),
  bindAbility({
    id: "gale-followup",
    eventKind: ActionEffect,
    match: {abilityId: galeIds, source: "Gale Sphere"},
    condition: ({state}: Data.context) => state.galeSafeSpots->Array.length > 0,
    suppressMs: Fixed(1000.0),
    postRun: followup,
  }),
  bindMapEffect({
    id: "arctic-assault",
    eventKind: MapEffect,
    match: {location: Many(iceWallCorner.keys), flags: One("00020001")},
    postRun: arctic,
  }),
]

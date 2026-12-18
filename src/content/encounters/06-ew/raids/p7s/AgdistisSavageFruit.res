open EncounterDefinition
open AgdistisSavageState
module Compass = CompassGeometry
module Evidence = PositionEvidence
module Position = PositionQueryFields

type event = {abilityId: string, targetId: string, id: string}
type observation = {state: state, event: event, world: Evidence.world, nowMs: float}
type fruit = {wave: int, eggs: array<Evidence.reference>}
type fruitContext = {...observation, capture: fruit, query?: Position.outcome}
type player = {id: option<string>, matches: string => bool}
type tetherWorld = {player: player, actor: option<string> => Evidence.actor}
type tetherContext = {state: state, event: event, world: tetherWorld, localState: dict<float>}

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"
let direction8 = CompassGeometry.direction8

let platforms = ["right", "left", "south"]
let platformByDirection = Map.fromArray([
  ("NW", "left"),
  ("W", "left"),
  ("NE", "right"),
  ("E", "right"),
  ("S", "south"),
])
let warPlatforms = Map.fromArray([("N+SE", "right"), ("N+SW", "left"), ("SE+SW", "south")])
let harvestByCast = Map.fromArray([("7A4F", Famine), ("7A50", Death), ("7A51", War)])
let tetherIds = Many(["0001", "0006", "0039", "0011"])
let center: Compass.point = {x: 100.0, y: 100.0}
let evidence: Evidence.options = {maxAgeMs: 500.0}
let eggWaves = [1, 4, 6, 7, 8, 9, 10]
let info = {severity: Info}

let octant = (position: Evidence.sample) =>
  Compass.bearingRadians(center, {x: position.x, y: position.y})->Option.map(direction8)

let platformOf = position =>
  octant(position)->Option.flatMap(direction => platformByDirection->Map.get(direction))

let birdPlatforms = (wave, left: Evidence.sample, right: Evidence.sample) =>
  if wave == 1 {
    let north = left.y < right.y ? left : right
    Some(
      authoredAlert(
        "platform",
        ~options={values: dict{"side": north.x < 100.0 ? "left" : "right"}},
      ),
    )
  } else {
    let leftPlatform = platformOf(left)
    let rightPlatform = platformOf(right)
    switch platforms->Array.filter(platform =>
      Some(platform) != leftPlatform && Some(platform) != rightPlatform
    ) {
    | [location] if wave == 7 =>
      Some(authoredAlert("platform", ~options={...info, values: dict{"side": location}}))
    | [location] =>
      let key = wave == 8 ? "famineOrientation" : "deathOrientation"
      Some(authoredAlert(key, ~options={...info, values: dict{"location": location}}))
    | _ => None
    }
  }

let bullPlatforms = (wave, bull) =>
  switch platformOf(bull) {
  | None => None
  | Some(location) if wave == 4 =>
    Some(authoredAlert("orientation", ~options={...info, values: dict{"location": location}}))
  | Some(location) =>
    switch platforms->Array.filter(platform => platform != location) {
    | [platform1, platform2] =>
      Some(
        authoredAlert(
          "twoPlatforms",
          ~options={...info, values: dict{"platform1": platform1, "platform2": platform2}},
        ),
      )
    | _ => None
    }
  }

let warPlatform = (first, second) =>
  switch (octant(first), octant(second)) {
  | (Some(first), Some(second)) =>
    let order = first < second ? first ++ "+" ++ second : second ++ "+" ++ first
    warPlatforms
    ->Map.get(order)
    ->Option.map(location =>
      authoredAlert("warOrientation", ~options={...info, values: dict{"location": location}})
    )
  | _ => None
  }

let eggPositions = (state: state, world: Evidence.world, wave) => {
  if !(eggWaves->Array.includes(wave)) {
    []
  } else {
    let eggs =
      state.eggs
      ->Array.filter(egg => world.actor(Some(egg.id)).matchesReference(Null.make(egg)))
      ->Array.toSorted((left, right) =>
        Float.compare(parseInt(left.id, 16), parseInt(right.id, 16))
      )
    if eggs->Array.length < 13 {
      []
    } else {
      switch wave {
      | 4 | 6 => eggs->Array.slice(~start=12, ~end=13)
      | 10 => eggs->Array.slice(~start=4, ~end=6)
      | _ => eggs->Array.slice(~start=8, ~end=10)
      }
    }
  }
}

let collectEgg = ({state, event, world}: observation) =>
  switch world.actor(Some(event.id)).reference->Null.toOption {
  | None => state
  | Some(actor) =>
    let others = state.eggs->Array.filter(egg => egg.id != actor.id)
    {...state, eggs: others->Array.concat([actor])}
  }

let startHarvest = ({state, event}: observation) => {
  ...state,
  harvest: harvestByCast->Map.get(event.abilityId)->Null.fromOption,
}

let advanceFruit = ({state}: fruitContext) => {...state, fruit: state.fruit + 1}
let captureFruit = ({state, world}: fruitContext): fruit => {
  wave: state.fruit,
  eggs: eggPositions(state, world, state.fruit),
}
let currentFruit = ({capture, state}: fruitContext) => capture.wave == state.fruit
let requestFruit = ({capture, nowMs}: fruitContext) =>
  if capture.eggs->Array.length == 0 {
    None
  } else {
    Some(
      Position.actors({
        actorIds: capture.eggs->Array.map((egg: Evidence.reference) => egg.id),
        notBeforeMs: nowMs,
        maxAgeMs: 500.0,
        timeoutMs: 500.0,
      }),
    )
  }

let warnFruit = (context: fruitContext): decision<state> => {
  let {capture, world} = context
  let {wave, eggs} = capture
  if !(eggWaves->Array.includes(wave)) {
    {}
  } else {
    let point = index =>
      eggs
      ->Array.get(index)
      ->Option.flatMap(actor => Evidence.sample(world, Null.make(actor), evidence, context.query))
    let alert = switch (point(0), point(1)) {
    | (Some(first), _) if wave == 4 || wave == 6 => bullPlatforms(wave, first)
    | (Some(first), Some(second)) if wave == 10 => warPlatform(first, second)
    | (Some(first), Some(second)) => birdPlatforms(wave, first, second)
    | _ => None
    }
    switch alert {
    | Some(alert) => {alerts: [alert]}
    | None => {diagnostic: InsufficientEvidence}
    }
  }
}

let forbiddenFruit = bindPositionExecution({
  id: "forbidden-fruit",
  eventKind: ActionExecution,
  match: {abilityId: One("7811"), source},
  updateState: advanceFruit,
  capture: captureFruit,
  delayMs: Fixed(500.0),
  guard: currentFruit,
  request: requestFruit,
  postRun: warnFruit,
})

let collecting = ({state, localState}: tetherContext) =>
  localState->Dict.get("closed") != Some(1.0) &&
    (state.harvest->Null.toOption->Option.isSome || state.fruit == 4)

let personal = ({event, world}: tetherContext) => world.player.matches(event.targetId)
let needsAssignments = ({state}: tetherContext) =>
  switch state.harvest->Null.toOption {
  | Some(Famine) | None => true
  | _ => false
  }

let targetKey = id => "target:" ++ id

let collectTarget = ({localState, event, world}: tetherContext) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) if localState->Dict.get(targetKey(id)) != Some(1.0) =>
    let next = Dict.copy(localState)
    next->Dict.set(targetKey(id), 1.0)
    next->Dict.set("targetCount", localState->Dict.get("targetCount")->Option.getOr(0.0) +. 1.0)
    next
  | _ => localState
  }

type tetherDecision = {
  localState?: dict<float>,
  alerts?: array<authoredAlert>,
  diagnostic?: diagnostic,
}
let warnTether = ({state, event}: tetherContext): tetherDecision => {
  let key = switch event.id {
  | "0006" => "bullTether"
  | "0011" => "warBirdTether"
  | _ => state.harvest->Null.toOption == Some(Famine) ? "famineMinotaurTether" : "minotaurTether"
  }
  {alerts: [authoredAlert(key, ~options=info)]}
}

let untetheredCallout = ({state, localState, world}: tetherContext) =>
  switch world.player.id {
  | None => None
  | Some(id) if localState->Dict.get(targetKey(id)) == Some(1.0) => None
  | Some(_) =>
    // The fourth Fruit has six assigned players. Famine has four.
    switch (state.harvest->Null.toOption, localState->Dict.get("targetCount")) {
    | (Some(Famine), Some(4.0)) => Some(authoredAlert("famineNoTether"))
    | (None, Some(6.0)) => Some(authoredAlert("noTether", ~options=info))
    | _ => None
    }
  }

type deadline = Warn | Close
let finishCollection = (context: tetherContext, deadline): tetherDecision => {
  let {localState, world} = context
  if localState->Dict.get("closed") == Some(1.0) {
    {}
  } else {
    let alert = untetheredCallout(context)
    if alert->Option.isNone && deadline == Warn {
      {}
    } else {
      let next = Dict.copy(localState)
      next->Dict.set("closed", 1.0)
      let alerts = alert->Option.mapOr([], value => [value])
      let diagnostic = world.player.id->Option.isNone ? Some(InsufficientEvidence) : None
      {localState: next, alerts, ?diagnostic}
    }
  }
}

type tetherTask = {oncePerRound: bool, key: unit => string}
type tetherMember = {
  match: tetherMatch,
  condition?: tetherContext => bool,
  preRun?: tetherContext => dict<float>,
  delayMs?: float,
  task?: tetherTask,
  postRun?: tetherContext => tetherDecision,
}
type harvestEvents = {@as("Tether") tether: array<tetherMember>}
type roundStarts = {startOn: abilities}
type harvestGroup = {
  id: string,
  eventGroup: string,
  round: roundStarts,
  condition: tetherContext => bool,
  events: harvestEvents,
}
external harvestGroup: harvestGroup => trigger = "%identity"

let harvestTethers = harvestGroup({
  id: "harvest-tethers",
  eventGroup: "harvestTethers",
  round: {startOn: Many(["forbidden-fruit", "harvest-start"])},
  condition: collecting,
  events: {
    tether: [
      {match: {id: tetherIds}, preRun: collectTarget},
      {
        match: {id: tetherIds},
        condition: personal,
        delayMs: 100.0,
        task: {oncePerRound: true, key: () => "personal"},
        postRun: warnTether,
      },
      {
        match: {id: tetherIds},
        condition: needsAssignments,
        delayMs: 100.0,
        task: {oncePerRound: true, key: () => "untethered"},
        postRun: context => finishCollection(context, Warn),
      },
      {
        match: {id: Many(["0006", "0039"])},
        delayMs: 200.0,
        task: {oncePerRound: true, key: () => "close"},
        postRun: context => finishCollection(context, Close),
      },
    ],
  },
})

let rules = [
  bindCombatantName({
    id: "record-egg",
    eventKind: AddedCombatant,
    match: {name: "Forbidden Fruit"},
    updateState: collectEgg,
  }),
  forbiddenFruit,
  bindAbility({
    id: "harvest-start",
    eventKind: StartsUsing,
    match: {abilityId: Many(["7A4F", "7A50", "7A51"]), source},
    updateState: startHarvest,
  }),
  harvestTethers,
]

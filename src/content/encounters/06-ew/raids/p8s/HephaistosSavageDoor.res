open EncounterDefinition
module Fight = HephaistosSavageState
type state = Fight.state
type context = Fight.context
type event = Fight.event
let source = Fight.source
let executionKey = Fight.executionKey
let personal = Fight.personal

let flare: castMatch = {abilityId: One("72CE"), source}
let uplift: castMatch = {abilityId: One("7935"), source}
let info = {severity: Info}
let byAbility = (event: event) => event.abilityId

let warnPinion = ({state, event}: context): decision<state> => {
  let direction = event.abilityId == "7912" ? "out" : "in"
  let suffix = state.conceptual->Null.toOption->Option.mapOr("", concept => "-" ++ concept)
  {
    state: {...state, conceptual: Null.null},
    alerts: [authoredAlert("move." ++ direction ++ suffix)],
  }
}

let pinion = bindInstancedAbility({
  id: "scorching-fang-suns-pinion",
  eventKind: StartsUsing,
  match: {abilityId: Many(["7912", "7913"]), source},
  instance: byAbility,
  suppressMs: Fixed(1000.0),
  postRun: warnPinion,
})

let warnConceptual = ({state, event}: context): decision<state> => {
  let conceptual = event.abilityId == "7914" ? "spread" : "stacks"
  {
    state: {...state, conceptual: Null.make(conceptual)},
    alerts: [authoredAlert("conceptual." ++ conceptual, ~options=info)],
  }
}

let warnMovement = ({state, event}: context): decision<state> => {
  let receiver = event.abilityId == "791E" ? "stacks" : "protean"
  let prefix = switch state.clone->Null.toOption {
  | Some(Fight.Bird) => "in-"
  | Some(Fight.Snake) => "out-"
  | None => ""
  }
  {state: {...state, clone: Null.null}, alerts: [authoredAlert("move." ++ prefix ++ receiver)]}
}

let countUplift = ({state, event}: context): decision<state> => {
  let upliftExecutions = state.upliftExecutions->Array.concat([executionKey(event)])
  let alert =
    silentAlert("number", {severity: Info, durationMs: 1700.0})->withValues(
      dict{"num": Numeric(Int.toFloat(upliftExecutions->Array.length))},
    )
  {state: {...state, upliftExecutions}, alerts: [alert]}
}

let warnUplift = ({state, event}: context): decision<state> => {
  let num = state.upliftExecutions->Array.indexOf(executionKey(event)) + 1
  if num == 0 {
    {}
  } else {
    {
      alerts: [
        authoredAlert("number", ~options={durationMs: 13300.0})->withValues(
          dict{"num": Numeric(Int.toFloat(num))},
        ),
      ],
    }
  }
}

let seenFlareClone = bindInstancedAbility({
  id: "seen-flare-clone",
  eventKind: StartsUsing,
  match: {abilityId: Many(["7952", "7953"])},
  condition: ({state}: context) => state.flareTargets->Array.length > 0,
  instance: byAbility,
  suppressMs: Fixed(1000.0),
  updateState: ({state, event}: context) => {
    ...state,
    clone: Null.make(event.abilityId == "7953" ? Fight.Bird : Fight.Snake),
  },
})

let newFlareHit = ({state, event}: context) => !(state.flareTargets->Array.includes(event.targetId))
let flareHit = (context: context): decision<state> => {
  let {state, event} = context
  let alerts = personal(context) ? [authoredAlert("flareAvoidProtean")] : []
  {state: {...state, flareTargets: state.flareTargets->Array.concat([event.targetId])}, alerts}
}

let flareMiss = ({state, world}: context): decision<state> => {
  let hit = state.flareTargets->Array.some(id => world.player.matches(id))
  let alerts = hit ? [] : [authoredAlert("flareInProtean", ~options=info)]
  {alerts: alerts}
}

let markCloneGorgospit = ({state}: context) => {...state, gorgospit: true}

let rules =
  [
    onCast("genesis", {abilityId: One("7944"), source}, aoe()),
    pinion,
    onCast(
      "flameviper",
      {abilityId: One("7945"), source},
      tankBusterSwap(~options={swapWithoutTarget: true}, ()),
    ),
    bindAbility({
      id: "conceptual-flare",
      eventKind: StartsUsing,
      match: {abilityId: Many(["7914", "7915"]), source},
      postRun: warnConceptual,
    }),
    onCast("octaflare", {abilityId: One("791D"), source}, spread(~options={severity: Alarm}, ())),
    bindAbility({
      id: "tetraflare-flamevipers",
      eventKind: StartsUsing,
      match: {abilityId: Many(["791E", "791F"]), source},
      postRun: warnMovement,
    }),
  ]
  ->Array.concat(HephaistosSavageLocations.rules)
  ->Array.concat([
    onCast("ektothermos", {abilityId: One("79EA"), source}, aoe()),
    bindAbility({
      id: "footprint",
      eventKind: ActionEffect,
      match: {abilityId: One("794B"), source},
      delayMs: Fixed(1500.0),
      suppressMs: Fixed(1000.0),
      response: knockback(),
    }),
    onCast("snaking-kick", {abilityId: One("794C"), source}, callout("global.getOut")),
  ])
  ->Array.concat(HephaistosSavageSnakes.rules)
  ->Array.concat([
    bindExecution({
      id: "uplift-count",
      eventKind: ActionExecution,
      match: uplift,
      postRun: countUplift,
    }),
    bindAbility({
      id: "uplift-personal",
      eventKind: ActionEffect,
      match: uplift,
      condition: personal,
      suppressMs: Fixed(1000.0),
      postRun: warnUplift,
    }),
  ])
  ->Array.concat(HephaistosSavageFootfalls.rules)
  ->Array.concat([
    seenFlareClone,
    bindAbility({
      id: "hemitheos-flare-hit",
      eventKind: ActionEffect,
      match: flare,
      condition: newFlareHit,
      postRun: flareHit,
    }),
    bindAbility({
      id: "hemitheos-flare-not-hit",
      eventKind: ActionEffect,
      match: flare,
      delayMs: Fixed(500.0),
      suppressMs: Fixed(1000.0),
      postRun: flareMiss,
    }),
    bindAbility({
      id: "snake-two-clones",
      eventKind: StartsUsing,
      match: {abilityId: One("7931"), source},
      updateState: markCloneGorgospit,
    }),
  ])

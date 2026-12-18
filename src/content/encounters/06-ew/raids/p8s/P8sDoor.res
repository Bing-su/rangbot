open EncounterDefinition
module Fight = P8sState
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

let pinion = Instanced.ability({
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
  let upliftExecutions = NumberedHits.record(state.upliftExecutions, executionKey(event))
  let alert =
    silentAlert("number", {severity: Info, durationMs: 1700.0})->withValues(
      dict{"num": Numeric(Int.toFloat(upliftExecutions->Array.length))},
    )
  {state: {...state, upliftExecutions}, alerts: [alert]}
}

let warnUplift = ({state, event}: context): decision<state> => {
  switch NumberedHits.claimPersonal(state.upliftExecutions, executionKey(event)) {
  | None => {}
  | Some((upliftExecutions, num)) => {
      state: {...state, upliftExecutions},
      alerts: [
        authoredAlert("number", ~options={durationMs: 13300.0})->withValues(
          dict{"num": Numeric(Int.toFloat(num))},
        ),
      ],
    }
  }
}

let seenFlareClone = Instanced.ability({
  id: "seen-flare-clone",
  eventKind: StartsUsing,
  match: {abilityId: Many(["7952", "7953"])},
  condition: ({state}: context) => state.seenFlare,
  instance: byAbility,
  suppressMs: Fixed(1000.0),
  updateState: ({state, event}: context) => {
    ...state,
    clone: Null.make(event.abilityId == "7953" ? Fight.Bird : Fight.Snake),
  },
})

let registerFlare = ({state, event}: context) => {
  ...state,
  seenFlare: true,
  flareHits: ActionTargets.register(state.flareHits, (event :> ActionExecutions.fields)),
}

let flareHit = ({state, event, world}: context): decision<state> => {
  let flareHits = ActionTargets.collect(state.flareHits, (event :> ActionTargets.fields))
  let personal = world.player.id->Option.mapOr(false, id => ActionTargets.hasHit(flareHits, id))
  if personal && !state.flareCalled {
    {state: {...state, flareHits, flareCalled: true}, alerts: [authoredAlert("flareAvoidProtean")]}
  } else {
    {state: {...state, flareHits}}
  }
}

let finishFlare = ({state, world}: context): decision<state> => {
  let next = {...state, flareHits: [], flareCalled: false}
  switch world.player.id {
  | _ if state.flareCalled => {state: next}
  | Some(id) if ActionTargets.hasHit(state.flareHits, id) => {
      state: next,
      alerts: [authoredAlert("flareAvoidProtean")],
    }
  | Some(_) if ActionTargets.completePlayers(state.flareHits)->Option.isSome => {
      state: next,
      alerts: [authoredAlert("flareInProtean", ~options=info)],
    }
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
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
  ->Array.concat(P8sLocations.rules)
  ->Array.concat([
    onCast("ektothermos", {abilityId: One("79EA"), source}, aoe()),
    onActionExecution(
      "footprint",
      {abilityId: One("794B"), source},
      knockback(),
      ~delayMs=1500.0,
      ~suppressMs=1000.0,
    ),
    onCast("snaking-kick", {abilityId: One("794C"), source}, callout("global.getOut")),
  ])
  ->Array.concat(P8sSnakes.rules)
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
      postRun: warnUplift,
    }),
  ])
  ->Array.concat(P8sFootfalls.rules)
  ->Array.concat([
    seenFlareClone,
    bindExecution({
      id: "hemitheos-flare-not-hit",
      eventKind: ActionExecution,
      match: flare,
      updateState: registerFlare,
      delayMs: Fixed(500.0),
      task: {policy: KeepPending},
      postRun: finishFlare,
    }),
    bindAbility({
      id: "hemitheos-flare-hit",
      eventKind: ActionEffect,
      match: flare,
      postRun: flareHit,
    }),
    bindAbility({
      id: "snake-two-clones",
      eventKind: StartsUsing,
      match: {abilityId: One("7931"), source},
      updateState: markCloneGorgospit,
    }),
  ])

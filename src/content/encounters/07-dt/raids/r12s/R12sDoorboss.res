open EncounterDefinition
module Fight = R12sState
module Model = R12sDoorbossModel
module Rules = R12sRules
type context = Fight.context
type state = Fight.state

let spotAlert = (key, directions, ~player=?, ~options: calloutOptions={}) => {
  let values = Dict.make()
  player->Option.forEach(player => values->Dict.set("player", player))
  let suffix = switch directions {
  | [] => ""
  | [first] =>
    values->Dict.set("first", first)
    "One"
  | _ =>
    directions->Array.get(0)->Option.forEach(first => values->Dict.set("first", first))
    directions->Array.get(1)->Option.forEach(second => values->Dict.set("second", second))
    "Two"
  }
  authoredAlert(key ++ suffix, ~options={...options, values})
}

let cleaveFor = (count): option<Model.cleave> =>
  switch count {
  | "40C" => Some(Front)
  | "40D" => Some(Right)
  | "40E" => Some(Back)
  | "40F" => Some(Left)
  | _ => None
  }

let grotesquerie = ({event, state, world}: context): Rules.result => {
  let self = world.player.matches(event.targetId)
  let spread = event.effectId == "1299"
  let group =
    event.effectId == "129A" && !self ? Fight.roleGroup(world, event.targetId) : Some(true)
  switch group {
  | None => Some(Rules.insufficient)
  | Some(false) => None
  | Some(true) if spread && !self => None
  | Some(true) =>
    let cleave = state.doorboss.cleave->Null.toOption
    let key = if spread && state.phase != Doorboss {
      "grotesquerieCurtainSpread"
    } else {
      (spread ? "grotesquerieSpread" : "grotesquerieStack") ++ (
        Option.isNone(cleave) ? "" : "Cleave"
      )
    }
    let values = dict{
      "target": self ? "self" : "other",
      "player": event.target,
      "cleave": cleave->Option.mapOr("unknown", Model.cleaveKey),
    }
    Some({alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 17000.0, values})]})
  }
}

let grotesquerie_rule = Instanced.effectDecision({
  id: "grotesquerie",
  eventKind: GainsEffect,
  match: {effectId: Many(["DE6", "129A", "1299"])},
  condition: (context: context) => context.event.effectId != "DE6" || Fight.isYou(context),
  delayMs: Computed(({event}: context) => event.effectId == "DE6" ? 0.0 : 200.0),
  instance: (event: Fight.event) => event.effectId,
  updateState: ({event, state}: context) =>
    switch event.effectId == "DE6" ? cleaveFor(event.count) : None {
    | Some(cleave) => {...state, doorboss: {...state.doorboss, cleave: Null.make(cleave)}}
    | None => state
    },
  postRun: (context: context) => context.event.effectId == "DE6" ? None : grotesquerie(context),
})

type orbsMatch = {name: string, npcBaseId: abilities}
type notification = {notifiedAtMs: float}
type orbs = {
  match: orbsMatch,
  updateState: Fight.local<notification> => state,
  initialLocalState: unit => notification,
  postRun: Fight.local<notification> => option<Rules.localDecision<notification>>,
  instance: Fight.event => string,
}
type action = {match: castMatch, updateState: context => state}
type slayerEvents = {@as("AddedCombatant") spawn: orbs, @as("ActionEffect") finish: action}

let mortalSlayer_rule = bindEventGroup({
  id: "mortal-slayer",
  events: (
    {
      spawn: {
        match: {name: "Lindwurm", npcBaseId: Many(["19200", "19201"])},
        updateState: ({event, state, world}: Fight.local<notification>) =>
          switch (Fight.actorId(world, event.id), event.x) {
          | (Some(id), CompassGeometry.Measured(x)) =>
            let color: Model.color = event.npcBaseId == "19200" ? Purple : Green
            {...state, doorboss: Model.observeOrb(state.doorboss, id, color, x)}
          | _ => state
          },
        initialLocalState: () => {notifiedAtMs: -12000.0},
        postRun: ({state, world, localState, nowMs}: Fight.local<notification>) =>
          switch state.doorboss.purpleSide->Null.toOption {
          | None => Some({diagnostic: InsufficientEvidence})
          | Some(_) if state.doorboss.conflictingOrbs => Some({diagnostic: InsufficientEvidence})
          | Some(_) if nowMs < localState.notifiedAtMs +. 12000.0 => None
          | Some(side) =>
            let severity = world.player.role() == Some(RaidTrigger.Tank) ? Alert : Info
            Some({
              localState: {notifiedAtMs: nowMs},
              alerts: [
                authoredAlert("mortalTanks" ++ Model.sideKey(side), ~options={severity: severity}),
              ],
            })
          },
        instance: _ => "orbs",
      },
      finish: {
        match: {abilityId: One("B495")},
        updateState: ({state}: context) => {
          ...state,
          doorboss: {
            ...state.doorboss,
            orbs: dict{},
            purpleSide: Null.null,
            conflictingOrbs: false,
          },
        },
      },
    }: slayerEvents
  ),
})

let memory = (event: Fight.event) => (event :> MemoryFields.event)
let blobSafePatterns_postRun = ({event, state}: context): Rules.result => {
  let entries = event->memory
  if MemoryFields.memoryNpcId(entries) != Some("1EBF29") {
    None
  } else {
    switch MemoryFields.memoryPosition(entries) {
    | Some({x, y}) => Some({state: {...state, doorboss: Model.observeBlob(state.doorboss, {x, y})}})
    | None => Some(Rules.insufficient)
    }
  }
}

let ravenousReachOne_condition = Fight.isDoorboss
let ravenousReachOne_postRun = ({event, state}: context): decision<state> => {
  let reach = event.abilityId == "B49A" ? "W" : "E"
  {
    state: {...state, doorboss: {...state.doorboss, reach: Null.make(reach)}},
    alerts: [authoredAlert(CompassGeometry.directionMessageKey(reach), ~options=info)],
  }
}
let actOneSafeSpots_postRun = ({state, world}: context): decision<state> =>
  switch world.player.role() {
  | None => Rules.insufficient
  | Some(role) =>
    let directions = Model.actOneSafeSpots(state.doorboss, role == Tank)
    directions->Array.length == 0
      ? Rules.insufficient
      : {alerts: [spotAlert("actSafe", directions, ~options=info)]}
  }
let actOneTargets_postRun = ({event, state, world}: context): Rules.result => {
  let self = world.player.matches(event.targetId)
  let role = world.player.role()
  let tankbuster = event.markerId == "0158"
  if (tankbuster && !self) || (!tankbuster && role == Some(RaidTrigger.Tank)) {
    None
  } else if !tankbuster && Option.isNone(role) {
    Some(Rules.insufficient)
  } else {
    let key = tankbuster ? "actTank" : self ? "actStackSelf" : "actStackOther"
    let directions = Model.actOneSafeSpots(state.doorboss, tankbuster)
    Some({
      alerts: [spotAlert(key, directions, ~options={durationMs: 5100.0}, ~player=event.target)],
    })
  }
}

let curtainSpots = (state: state) =>
  switch state.doorboss.curtainCorner->Null.toOption {
  | Some(NE) => ["NE", "SW"]
  | Some(NW) => ["NW", "SE"]
  | None => []
  }
let curtainChains_condition = context => Fight.isCurtain(context) && Fight.isYou(context)
let curtainChains_postRun = ({state}: context): decision<state> => {
  alerts: [spotAlert("curtainChains", curtainSpots(state), ~options=info)],
}

type curtainCapture = {outputId: string, expiresAtMs: float}
type curtainContext = Fight.queried<curtainCapture>
let curtainCondition = ({event, state, world}: curtainContext) =>
  state.phase == CurtainCall && world.player.matches(event.targetId)
let captureCurtain = ({nowMs}: curtainContext): curtainCapture => {
  outputId: "curtain-release:" ++ Float.toString(nowMs),
  expiresAtMs: nowMs +. 3000.0,
}

let curtainRelease = bindEffectPosition({
  id: "curtain-release",
  eventKind: LosesEffect,
  match: {effectId: One("1291")},
  condition: curtainCondition,
  capture: captureCurtain,
  postRun: ({context, state, capture}: curtainContext) => {
    let directions = curtainSpots(state)
    let options: calloutOptions = {id: capture.outputId, expiresAtMs: capture.expiresAtMs}
    let alert = if directions->Array.length == 0 || context.options.curtainCallStrat == "ns" {
      authoredAlert("avoidBlobs", ~options)
    } else {
      spotAlert("curtainSafe", directions, ~options)
    }
    {alerts: [Rules.withoutDuration(alert)]}
  },
})

let curtainDirection = bindEffectPositionDecision({
  id: "curtain-direction",
  eventKind: LosesEffect,
  match: {effectId: One("1291")},
  condition: curtainCondition,
  capture: captureCurtain,
  guard: ({context, state}: curtainContext) =>
    context.options.curtainCallStrat == "ns" &&
      Option.isSome(state.doorboss.curtainCorner->Null.toOption),
  request: ({world}: curtainContext) =>
    world.player.id->Option.map(id =>
      PositionQueryFields.actors({actorIds: [id], maxAgeMs: 100.0, timeoutMs: 1000.0})
    ),
  postRun: ({state, query, world, capture}: curtainContext) =>
    query
    ->PositionQueryFields.positions
    ->Option.flatMap(positions =>
      positions->Array.find(sample => world.player.matches(sample.actorId))
    )
    ->Option.flatMap(sample =>
      Model.curtainSafeSpot(state.doorboss.curtainCorner, {x: sample.x, y: sample.y})
    )
    ->Option.map(direction => {
      let key = CompassGeometry.directionMessageKey(direction)
      let expiresAtMs = capture.expiresAtMs
      {
        alerts: [
          authoredAlert(key, ~options={id: capture.outputId, expiresAtMs}),
          authoredAlert(key, ~options={expiresAtMs: expiresAtMs})->Rules.hidden,
        ],
      }
    }),
})

let rules = [
  mortalSlayer_rule,
  bindMemory({
    id: "blob-safe-patterns",
    eventKind: CombatantMemory,
    match: {change: One("Add")},
    postRun: blobSafePatterns_postRun,
  }),
  grotesquerie_rule,
  bindExecution({
    id: "ravenous-reach-one",
    eventKind: ActionExecution,
    match: {abilityId: Many(["B49A", "B49B"]), source: "Lindwurm"},
    condition: ravenousReachOne_condition,
    postRun: ravenousReachOne_postRun,
  }),
  bindExecution({
    id: "act-one-safe-spots",
    eventKind: ActionExecution,
    match: {abilityId: One("B49D"), source: "Lindwurm"},
    delayMs: Fixed(300.0),
    suppressMs: Fixed(9999000.0),
    postRun: actOneSafeSpots_postRun,
  }),
  bindMarkerDecision({
    id: "act-one-targets",
    eventKind: HeadMarker,
    match: {markerId: Many(["00A1", "0158"])},
    postRun: actOneTargets_postRun,
  }),
  bindEffect({
    id: "curtain-chains",
    eventKind: GainsEffect,
    condition: curtainChains_condition,
    match: {effectId: One("1291")},
    postRun: curtainChains_postRun,
  }),
  curtainRelease,
  curtainDirection,
]

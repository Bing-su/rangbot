open EncounterDefinition
module Data = ZeromusExtremeState

type state = Data.state
type player = {matches: string => bool}
type actor = {id: option<string>}
type world = {player: player, actor: option<string> => actor}
type namedTarget = {target: string, targetId: string}
type personalContext = {...targetContext, state: state}
type targetContext = {event: namedTarget, state: state, world: world}
type playerContext = {state: state, world: world}
type flowEvent = {location: string}
type flowContext = {state: state, event: flowEvent}
type sable = {...ActionExecutions.fields, target: string, targetId: string}
type sableContext = {state: state, event: sable, world: world}
type tether = {sourceId: string, targetId: string, source: string, target: string}
type tetherContext = {event: tether, world: world}

let boss = Data.boss
let flow = matchLocations([("02", Data.North), ("03", Data.Middle), ("04", Data.South)])

let sableKey = (event: sable) =>
  ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields))

let sableThread = ({state, event, world}: sableContext): decision<state> => {
  let count = state.sableCount == 1 ? 6.0 : 7.0
  let values = dict{"count": Numeric(count)}
  let key = if world.player.matches(event.targetId) {
    "lineStackOnYou"
  } else if event.target != "" {
    values->Dict.set("player", Text(event.target))
    "lineStackOn"
  } else {
    "lineStack"
  }
  {
    state: {...state, pendingSable: Null.null},
    alerts: [authoredAlert(key)->withValues(values)],
  }
}

let darkMatter = ({state, event, world}: targetContext): decision<state> =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) if !(state.busters->Array.includes(id)) => {
      state: {...state, busters: state.busters->Array.concat([id])},
      alerts: world.player.matches(id) ? [authoredAlert("global.tankBusterOnYou")] : [],
    }
  | _ => {}
  }

let darkStack = ({state, world}: playerContext): decision<state> => {
  let {target, forkedOnYou} = state.beckons
  let next = {...state, beckons: Data.emptyBeckons}
  switch target->Null.toOption {
  | Some(target) if !forkedOnYou && !(state.busters->Array.some(world.player.matches)) =>
    let cue = world.player.matches(target.id)
      ? authoredAlert("global.stackOnYou")
      : authoredAlert("global.stackOnPlayer", ~options={values: dict{"player": target.name}})
    {state: next, alerts: [cue]}
  | _ => {state: next}
  }
}

let fracture = ({state, event}: Data.castContext): decision<state> => {
  let east = event.abilityId == "8B3C"
  let key = "global.direction." ++ (east ? "NE" : "NW")
  let alerts = if state.blackHoleOnYou {
    [authoredAlert(east ? "eastBlackHole" : "westBlackHole", ~options=alarm), silentAlert(key, {})]
  } else {
    [authoredAlert(key, ~options={speechKey: key})]
  }
  {state: {...state, blackHoleOnYou: false}, alerts}
}

let nox = ({state, event, world}: targetContext): decision<state> =>
  switch world.actor(Some(event.targetId)).id {
  | Some(id) if !(state.noxTargets->Array.includes(id)) =>
    let alerts = switch state.flareMechanic->Null.toOption {
    | Some(rule) if world.player.matches(id) =>
      let key = rule == Data.Stack ? "partnersNox" : "spreadNox"
      [authoredAlert(key, ~options=alarm)]
    | _ => []
    }
    {state: {...state, noxTargets: state.noxTargets->Array.concat([id])}, alerts}
  | _ => {}
  }

let noxOthers = ({state, world}: playerContext): decision<state> => {
  let alerts = switch state.flareMechanic->Null.toOption {
  | Some(rule) if !(state.noxTargets->Array.some(world.player.matches)) => [
      authoredAlert(rule == Data.Stack ? "partnerStack" : "global.spread"),
    ]
  | _ => []
  }
  {alerts: alerts}
}

let consumeFlow = (state: state, fallback, suffix): decision<state> => {
  let cue = switch state.flow->Null.toOption {
  | Some(lane) => Data.laneKey(lane) ++ suffix
  | None => fallback
  }
  {state: {...state, flow: Null.null}, alerts: [authoredAlert(cue)]}
}

let rift = ({state}: Data.context) => {
  ...state,
  phase: Data.TwoPhase,
  beckons: {...state.beckons, target: Null.null},
}

let cue = (id, eventId, alert) =>
  bindTimelineCue({
    id,
    eventId: One(eventId),
    beforeMs: 13000.0,
    suppressMs: 20000.0,
    alert,
  })

let encounter = define({
  id: "ew-trial-zeromus-ex",
  zoneId: Zone("491"),
  initialState: Data.initialState,
  triggers: [
    cue("flare-cue", "fight/opening/flare-1018", authoredAlert("global.getTowers", ~options=info)),
    cue("big-bang-cue", "fight/opening/big-bang-1581", authoredAlert("global.spread")),
    cue("big-crunch-cue", "fight/opening/big-crunch-2880", authoredAlert("global.spread")),
    onGainsEffect("abyssal-nox", {effectId: One("6E9")}, callout("healToFull"), ~suppressMs=5000.0),
    bindExecution({
      id: "sable-thread-start",
      eventKind: ActionExecution,
      match: {abilityId: One("8AEF"), source: boss},
      updateState: ({state, event}: sableContext) => {
        ...state,
        sableCount: state.sableCount + 1,
        pendingSable: Null.make(sableKey(event)),
      },
    }),
    bindExecution({
      id: "sable-thread-damage",
      eventKind: ActionExecution,
      match: {abilityId: One("8B38"), source: boss},
      updateState: ({state}: Data.context) => {...state, pendingSable: Null.null},
    }),
    bindAbility({
      id: "sable-thread",
      eventKind: ActionEffect,
      match: {abilityId: One("8AEF"), source: boss, targetIndex: 0},
      condition: ({state, event}: sableContext) => state.pendingSable == Null.make(sableKey(event)),
      postRun: sableThread,
    }),
    bindMarker({
      id: "dark-matter-target",
      eventKind: HeadMarker,
      match: {markerId: One("016C")},
      postRun: darkMatter,
    }),
    bindMarker({
      id: "dark-matter-others",
      eventKind: HeadMarker,
      match: {markerId: One("016C")},
      delayMs: Fixed(500.0),
      suppressMs: Fixed(2000.0),
      postRun: ({state, world}: playerContext) => {
        alerts: state.busters->Array.some(world.player.matches)
          ? []
          : [authoredAlert("tankBusters", ~options=info)],
      },
    }),
    bindExecution({
      id: "dark-matter-cleanup",
      eventKind: ActionExecution,
      match: {abilityId: One("8B84"), source: boss},
      suppressMs: Fixed(5000.0),
      updateState: ({state}: Data.context) => {
        ...state,
        busters: [],
        beckons: Data.emptyBeckons,
      },
    }),
    bindAbility({
      id: "visceral-whirl",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8B43", "8B46"]), source: boss},
      postRun: ({state, event}: Data.castContext) => {
        let key = event.abilityId == "8B43" ? "whirlNe" : "whirlNw"
        {
          state: {...state, blasts: Dict.make(), blastWave: state.blastWave + 1},
          alerts: [authoredAlert(key, ~options=info)],
        }
      },
    }),
    ZeromusExtremeBlasts.rule,
    onCast(
      "crunch-or-bang",
      {abilityId: Many(["8B4C", "8B4D"]), source: boss},
      callout("global.bleedAoe", ~options=info),
    ),
    EffectReminder.personal(
      "forked-lightning",
      {effectId: One("ED7")},
      callout("forkedLightning", ~options={severity: Alarm, durationMs: 5000.0}),
      ~at=BeforeExpiry(6000.0),
      ~updateState=({state}: EffectReminder.context<state>) => {
        ...state,
        beckons: {...state.beckons, forkedOnYou: true},
      },
    ),
    bindMarker({
      id: "dark-beckons-target",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      condition: ({state}: targetContext) => state.phase == Data.OnePhase,
      updateState: ({state, event, world}: targetContext) =>
        switch world.actor(Some(event.targetId)).id {
        | Some(id) => {
            let target = Null.make({Data.id, name: event.target})
            {...state, beckons: {...state.beckons, target}}
          }
        | None => state
        },
    }),
    bindMarker({
      id: "dark-beckons-stack",
      eventKind: HeadMarker,
      match: {markerId: Many(["003E", "016C"])},
      condition: ({state}: playerContext) =>
        state.phase == Data.OnePhase && state.beckons.target != Null.null,
      delayMs: Computed(
        ({state}: playerContext) => state.busters->Array.length >= 2 ? 0.0 : 1000.0,
      ),
      suppressMs: Fixed(10000.0),
      postRun: darkStack,
    }),
    EffectReminder.personal(
      "acceleration-bomb",
      {effectId: One("A61")},
      stopEverything(),
      ~at=BeforeExpiry(3000.0),
    ),
    onHeadMarker("bait-tethers", One("0146"), callout("groupMiddle"), ~suppressMs=5000.0),
    bindTether({
      id: "break-tether",
      eventKind: Tether,
      match: {id: Many(["00A3", "010B"])},
      condition: ({event, world}: tetherContext) =>
        world.player.matches(event.sourceId) || world.player.matches(event.targetId),
      suppressMs: Fixed(10000.0),
      postRun: ({event, world}: tetherContext) => {
        let partner = world.player.matches(event.sourceId) ? event.target : event.source
        {alerts: [authoredAlert("breakTether", ~options={values: dict{"partner": partner}})]}
      },
    }),
    bindMarker({
      id: "black-hole",
      eventKind: HeadMarker,
      match: {markerId: One("014A")},
      condition: ({event, world}: personalContext) => isTarget({event, world}),
      updateState: ({state}: personalContext) => {...state, blackHoleOnYou: true},
    }),
    bindAbility({
      id: "fractured-eventide",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8B3C", "8B3D"]), source: boss},
      postRun: fracture,
    }),
    bindAbility({
      id: "flare-towers",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8B5E", "8B5F"]), source: boss},
      postRun: ({state, event}: Data.castContext) => {
        let spread = event.abilityId == "8B5E"
        let key = spread ? "towersSpread" : "towersPartners"
        {
          state: {
            ...state,
            flareMechanic: Null.make(spread ? Data.Spread : Data.Stack),
            noxTargets: [],
          },
          alerts: [authoredAlert(key, ~options={durationMs: 6000.0})],
        }
      },
    }),
    bindMarker({
      id: "nox-target",
      eventKind: HeadMarker,
      match: {markerId: One("00C5")},
      postRun: nox,
    }),
    bindMarker({
      id: "nox-others",
      eventKind: HeadMarker,
      match: {markerId: One("00C5")},
      delayMs: Computed(
        ({state}: playerContext) => state.noxTargets->Array.length >= 2 ? 0.0 : 500.0,
      ),
      suppressMs: Fixed(5000.0),
      postRun: noxOthers,
    }),
    bindAbility({
      id: "rend-the-rift",
      eventKind: StartsUsing,
      match: {abilityId: One("8C0D"), source: boss},
      updateState: rift,
      response: aoe(),
    }),
    bindExecution({
      id: "rend-the-rift-fallback",
      eventKind: ActionExecution,
      match: {abilityId: One("8C0D"), source: boss},
      updateState: rift,
    }),
    onActionExecution(
      "nostalgia",
      {abilityId: One("8B6B"), source: boss},
      bigAoe(),
      ~suppressMs=5000.0,
    ),
    bindMapEffect({
      id: "flow-of-the-abyss",
      eventKind: MapEffect,
      match: {flags: One("00020001"), location: Many(flow.keys)},
      postRun: ({state, event}: flowContext) =>
        switch flow.get(event.location) {
        | None => {}
        | Some(lane) => {
            state: {...state, flow: Null.make(lane)},
            alerts: [authoredAlert(Data.laneKey(lane), ~options=info)],
          }
        },
    }),
    bindMarker({
      id: "akh-rhai",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      condition: ({event, world}: personalContext) => isTarget({event, world}),
      postRun: ({state}: personalContext) => consumeFlow(state, "global.spread", "Spread"),
    }),
    onActionExecution(
      "akh-rhai-followup",
      {abilityId: One("8B74"), source: boss},
      moveAway(),
      ~suppressMs=5000.0,
    ),
    bindMarker({
      id: "umbral-prism",
      eventKind: HeadMarker,
      match: {markerId: One("00D3")},
      suppressMs: Fixed(2000.0),
      postRun: ({state}: Data.context) => consumeFlow(state, "enumeration", "Enumeration"),
    }),
    bindMarker({
      id: "umbral-rays",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      condition: ({state}: Data.context) => state.phase == Data.TwoPhase,
      postRun: ({state}: Data.context) => consumeFlow(state, "global.stackMarker", "Stack"),
    }),
  ],
})

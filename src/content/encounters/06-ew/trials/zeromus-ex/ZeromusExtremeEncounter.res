open EncounterDefinition
module Data = ZeromusExtremeState

type state = Data.state
type player = {matches: string => bool}
type actor = {id: option<string>}
type world = {player: player, actor: option<string> => actor}
type namedTarget = {target: string, targetId: string}
type personalContext = {...targetContext, state: state}
type expiryContext = {...targetedEffectContext, state: state}
type targetContext = {event: namedTarget, state: state, world: world}
type playerContext = {state: state, world: world}
type flowEvent = {location: string}
type flowContext = {state: state, event: flowEvent}
type sable = {...ActionExecutions.fields, target: string, targetId: string}
type sableContext = {state: state, event: sable, world: world}
type tether = {sourceId: string, targetId: string, source: string, target: string}
type tetherContext = {event: tether, world: world}

external executionFields: sable => ActionExecutions.fields = "%identity"

let boss = Data.boss
let info = {severity: Info}
let flow = matchLocations([("02", Data.North), ("03", Data.Middle), ("04", Data.South)])

let sableKey = event => ActionExecutions.actionExecutionKey(executionFields(event))

let sableThread = ({state, event, world}: sableContext): decision<state> => {
  let count = state.sableExecutions->Array.length == 0 ? 6.0 : 7.0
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
    state: {...state, sableExecutions: state.sableExecutions->Array.concat([sableKey(event)])},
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
  let next = {...state, stack: Null.null, forkedOnYou: false}
  switch state.stack->Null.toOption {
  | Some(target) if !state.forkedOnYou && !(state.busters->Array.some(world.player.matches)) =>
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
    [
      authoredAlert(east ? "eastBlackHole" : "westBlackHole", ~options={severity: Alarm}),
      silentAlert(key, {}),
    ]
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
      [authoredAlert(key, ~options={severity: Alarm})]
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

let rift = ({state}: Data.context) => {...state, phase: Data.TwoPhase, stack: Null.null}

let cue = (id, eventId, alert) =>
  bindTimelineCue({
    id,
    on: {
      kind: TimelineCue,
      eventId: One(eventId),
      beforeMs: 13000.0,
      suppressMs: 20000.0,
    },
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
    bindEffect({
      id: "abyssal-nox",
      eventKind: GainsEffect,
      match: {effectId: One("6E9")},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("healToFull"),
    }),
    bindAbility({
      id: "sable-thread",
      eventKind: ActionEffect,
      match: {abilityId: One("8AEF"), source: boss},
      condition: ({state, event}: sableContext) =>
        !(state.sableExecutions->Array.includes(sableKey(event))),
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
    bindAbility({
      id: "dark-matter-cleanup",
      eventKind: ActionEffect,
      match: {abilityId: One("8B84"), source: boss},
      suppressMs: Fixed(5000.0),
      updateState: ({state}: Data.context) => {
        ...state,
        busters: [],
        forkedOnYou: false,
        stack: Null.null,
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
    bindAbility({
      id: "crunch-or-bang",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8B4C", "8B4D"]), source: boss},
      alert: authoredAlert("global.bleedAoe", ~options=info),
    }),
    bindEffect({
      id: "forked-lightning",
      eventKind: GainsEffect,
      match: {effectId: One("ED7")},
      condition: ({event, world}: expiryContext) => isEffectTarget({event, world}),
      updateState: ({state}: expiryContext) => {...state, forkedOnYou: true},
      delayMs: Computed(
        ({event}: expiryContext) => ReactionTiming.remaining(event.durationMs, 6000.0),
      ),
      alert: authoredAlert("forkedLightning", ~options={severity: Alarm, durationMs: 5000.0}),
    }),
    bindMarker({
      id: "dark-beckons-target",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      condition: ({state}: targetContext) => state.phase == Data.OnePhase,
      updateState: ({state, event, world}: targetContext) =>
        switch world.actor(Some(event.targetId)).id {
        | Some(id) => {...state, stack: Null.make({Data.id, name: event.target})}
        | None => state
        },
    }),
    bindMarker({
      id: "dark-beckons-stack",
      eventKind: HeadMarker,
      match: {markerId: Many(["003E", "016C"])},
      condition: ({state}: playerContext) =>
        state.phase == Data.OnePhase && state.stack != Null.null,
      delayMs: Computed(
        ({state}: playerContext) => state.busters->Array.length >= 2 ? 0.0 : 1000.0,
      ),
      suppressMs: Fixed(10000.0),
      postRun: darkStack,
    }),
    bindEffect({
      id: "acceleration-bomb",
      eventKind: GainsEffect,
      match: {effectId: One("A61")},
      condition: isEffectTarget,
      delayMs: Computed(effectLeadTime(3000.0, _)),
      response: stopEverything(),
    }),
    bindMarker({
      id: "bait-tethers",
      eventKind: HeadMarker,
      match: {markerId: One("0146")},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("groupMiddle"),
    }),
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
    bindAbility({
      id: "rend-the-rift-fallback",
      eventKind: ActionEffect,
      match: {abilityId: One("8C0D"), source: boss},
      updateState: rift,
    }),
    bindAbility({
      id: "nostalgia",
      eventKind: ActionEffect,
      match: {abilityId: One("8B6B"), source: boss},
      suppressMs: Fixed(5000.0),
      response: bigAoe(),
    }),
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
    bindAbility({
      id: "akh-rhai-followup",
      eventKind: ActionEffect,
      match: {abilityId: One("8B74"), source: boss},
      suppressMs: Fixed(5000.0),
      response: moveAway(),
    }),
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

open EncounterDefinition
module Fight = SildihnState
module Input = CombatContext
module Compass = CompassGeometry
module Evidence = PositionEvidence
type context = Fight.context
type state = Fight.state

let silkie = "Silkie"
let silkenPuff = "Silken Puff"
let puffEffects: effectMatch = {target: silkenPuff, effectId: Many(["CE9", "CEA", "CEB"])}
let sudsEffects: effectMatch = {target: silkie, effectId: Many(["CE1", "CE2", "CE3"])}
let ewer = "Eastern Ewer"
let center: Compass.point = {x: -335.0, y: -155.0}

let freshPuff_updateState = ({state}: context) => {
  ...state,
  silkie: {
    ...state.silkie,
    puffRound: state.silkie.puffRound + 1,
    puffs: dict{},
    pendingPuffs: dict{},
    safeAfterBait: Null.null,
  },
}
type capture = {round: int, actor: Null.t<Evidence.reference>}
type puffContext = Input.query<state, capture>
let puffEvidence: Evidence.options = {maxAgeMs: 1000.0}
let trackPuffs = (state: state) => state.silkie.puffRound < 4
let silkenPuffGain_condition = ({state}: puffContext) => trackPuffs(state)
let silkenPuffGain_updateState = ({state, event}: puffContext) => {
  ...state,
  silkie: {
    ...state.silkie,
    pendingPuffs: Input.collect(state.silkie.pendingPuffs, event.targetId, event.effectId),
  },
}
let silkenPuffGain_capture = ({state, event, world}: puffContext) => {
  round: state.silkie.puffRound,
  actor: world.actor(Some(event.targetId)).reference,
}
let silkenPuffGain_guard = ({state, capture, event}: puffContext) =>
  state.silkie.puffRound == capture.round &&
    state.silkie.pendingPuffs->Dict.get(event.targetId) == Some(event.effectId)
let silkenPuffGain_request = ({world, capture}: puffContext) =>
  Evidence.missingPositionRequest(
    Input.positionWorld(world),
    [capture.actor],
    puffEvidence,
    {maxAgeMs: 750.0, timeoutMs: 750.0},
  )
let silkenPuffGain_postRun = ({capture, world, query, state, event}: puffContext): decision<
  state,
> => {
  let position = Evidence.sample(Input.positionWorld(world), capture.actor, puffEvidence, query)
  let direction =
    position->Option.flatMap(point =>
      Compass.bearingRadians(
        center,
        {x: Math.floor(point.x), y: Math.floor(point.y)},
      )->Option.map(bearing => (Input.direction8(bearing), Math.floor(point.y)))
    )
  switch direction {
  | None => {diagnostic: InsufficientEvidence}
  | Some((direction, y)) =>
    let puff: Fight.puff = {direction, y, effect: event.effectId}
    {
      state: {
        ...state,
        silkie: {...state.silkie, puffs: Input.collect(state.silkie.puffs, event.targetId, puff)},
      },
    }
  }
}

let silkenPuffLoss_condition = ({state}: context) => trackPuffs(state)
let silkenPuffLoss_updateState = ({state, event}: context) => {
  let {puffs, pendingPuffs} = state.silkie
  let id = event.targetId
  let active = puffs->Dict.get(id)->Option.mapOr(false, puff => puff.effect == event.effectId)
  let pending = pendingPuffs->Dict.get(id) == Some(event.effectId)
  if !active && !pending {
    state
  } else {
    {
      ...state,
      silkie: {
        ...state.silkie,
        puffs: active ? Input.remove(puffs, id) : puffs,
        pendingPuffs: pending ? Input.remove(pendingPuffs, id) : pendingPuffs,
      },
    }
  }
}
let silkieSudsGain_updateState = ({state, event}: context) => {
  ...state,
  silkie: {...state.silkie, suds: Null.make(event.effectId)},
}
let silkieSudsLoss_condition = ({state, event}: context) =>
  state.silkie.suds->Null.toOption == Some(event.effectId)
let silkieSudsLoss_updateState = ({state}: context) => {
  ...state,
  silkie: {...state.silkie, suds: Null.null},
}

let puffAlert = (state: Fight.silkie, right) => {
  let puffs = state.puffs->Dict.valuesToArray
  let unaffected = puffs->Array.find(puff => puff.direction == (right ? "SW" : "SE"))
  switch unaffected {
  | Some(puff) if puffs->Array.length == 3 =>
    let mirrored = right ? "SE" : "SW"
    let first = puff.effect == "CEA" ? mirrored : "N"
    let second = first == "N" ? mirrored : "N"
    authoredAlert(
      "puffStack",
      ~options={durationMs: 8000.0, values: dict{"first": first, "second": second}},
    )
  | _ => authoredAlert("puffStackFallback", ~options={durationMs: 8000.0})
  }
}
let firstPuff_condition = ({state}: context) => state.silkie.puffRound == 1
let firstPuff_guard = firstPuff_condition
let firstPuff_postRun = cleanRight =>
  ({state, event}: context): decision<state> => {
    alerts: [puffAlert(state.silkie, event.abilityId == cleanRight)],
  }
let startSoap = ({state, event}: context) => {
  ...state,
  silkie: {
    ...state.silkie,
    soapRound: state.silkie.soapRound + 1,
    pendingSoap: Null.make(Input.executionKey(event)),
  },
}
let slipperySoapStack_condition = ({state, event}: context) =>
  state.silkie.pendingSoap == Null.make(Input.executionKey(event))

let slipperySoapStack_postRun = ({state, event, world}: context): decision<state> => {
  let next = {...state, silkie: {...state.silkie, pendingSoap: Null.null}}
  let wind = state.silkie.suds->Null.toOption == Some("CE1")
  let alert = if !world.player.matches(event.targetId) {
    let key = wind ? "frontOfStackKnockback" : "frontOfStack"
    authoredAlert(key, ~options={values: dict{"player": Input.targetName(event)}})
  } else {
    let key = if wind {
      "behindPartyKnockback"
    } else {
      switch state.silkie.soapRound {
      | 1 => "behindPuff"
      | 3 => "behindPuffs"
      | _ => "behindParty"
      }
    }
    authoredAlert(key)
  }
  {state: next, alerts: [alert]}
}

let slipperySoapIce_condition = ({state}: context) =>
  state.silkie.suds->Null.toOption == Some("CE2")
let slipperySoapIce_delayMs = ({event}: context) =>
  ReactionTiming.remaining(event.castTimeMs, 1500.0)
let slipperySoapAfter_postRun = ({state}: context): decision<state> => {
  let key = switch state.silkie.suds->Null.toOption {
  | Some("CE1") => Some("global.getUnder")
  | Some("CE2") => Some("soapIntercards")
  | Some("CE3") => Some("soapSpreadCardinals")
  | _ => None
  }
  let alerts = key->Option.mapOr([], key => [authoredAlert(key, ~options=info)])
  {state: {...state, silkie: {...state.silkie, pendingSoap: Null.null}}, alerts}
}

let carpetBeater_postRun = ({state, event, world}: context): decision<state> => {
  let beaterRound = state.silkie.beaterRound + 1
  let next = {...state, silkie: {...state.silkie, beaterRound}}
  if world.player.matches(event.targetId) {
    let warning =
      beaterRound == 2
        ? authoredAlert("beaterPuffs")
        : authoredAlert("global.tankBusterOnYou", ~options=info)
    {state: next, alerts: [warning]}
  } else if world.player.isRole("tank") || world.player.isRole("healer") {
    {
      state: next,
      alerts: [
        authoredAlert(
          "global.tankBusterOnPlayer",
          ~options={...info, values: dict{"player": Input.targetName(event)}},
        ),
      ],
    }
  } else {
    {state: next}
  }
}
let soapingSpree_postRun = ({state}: context): decision<state> => {
  let spreeRound = state.silkie.spreeRound + 1
  let next = {...state, silkie: {...state.silkie, spreeRound}}
  if spreeRound == 2 || spreeRound == 3 {
    {state: next}
  } else {
    let key = switch state.silkie.suds->Null.toOption {
    | Some("CE1") => "global.getUnder"
    | Some("CE2") => "soapIntercards"
    | _ => spreeRound == 1 ? "underPuff" : "avoidPuffs"
    }
    {state: next, alerts: [authoredAlert(key, ~options=info)]}
  }
}

type puffTether = {source: string}
external puffTether: logRule<tetherEvent, puffTether, context, state, 'result> => trigger =
  "%identity"
let secondPuffTether_condition = (context: context) =>
  context.state.silkie.puffRound == 2 && Input.isYou(context)
let secondPuffSafe_condition = secondPuffTether_condition
let secondPuffTether_postRun = ({state, event}: context): decision<state> => {
  let suds = state.silkie.suds->Null.toOption
  let wind = suds == Some("CE1")
  if !wind && suds != Some("CE2") {
    {alerts: [authoredAlert("baitPuff", ~options={durationMs: 6000.0})]}
  } else {
    switch state.silkie.puffs->Dict.get(event.sourceId) {
    | Some(puff) if puff.effect != "CE9" =>
      let safeAfterBait = Null.make(wind ? "puffMiddleSafe" : "puffIntercardSafe")
      let values = dict{
        "tail": wind ? "green" : "blue",
        "dir": puff.direction,
        "puff": puff.effect == "CEA" ? "blue" : "yellow",
      }
      {
        state: {...state, silkie: {...state.silkie, safeAfterBait}},
        alerts: [authoredAlert("puffBaitPosition", ~options={durationMs: 6000.0, values})],
      }
    | _ => {diagnostic: InsufficientEvidence}
    }
  }
}
let secondPuffSafe_postRun = ({state}: context): option<decision<state>> =>
  switch state.silkie.safeAfterBait->Null.toOption {
  | Some(key) if state.silkie.puffRound == 2 =>
    Some({
      state: {...state, silkie: {...state.silkie, safeAfterBait: Null.null}},
      alerts: [authoredAlert(key)],
    })
  | _ => None
  }

let thirdPuff_postRun = ({state}: context): decision<state> => {
  let puffs = state.silkie.puffs->Dict.valuesToArray
  puffs->Array.sort((a, b) => String.compare(a.effect, b.effect))
  let options: calloutOptions = {durationMs: 6000.0}
  let alert = switch puffs {
  | [first, second] =>
    let dir = (first.effect == "CEA" ? second.y : first.y) < center.y ? "N" : "S"
    let values = dict{"dir": dir}
    switch (first.effect, second.effect) {
    | ("CE9", "CEB") => authoredAlert("underGreenPuff", ~options={...options, values})
    | ("CEA", "CEB") => authoredAlert("besideYellowPuff", ~options={...options, values})
    | ("CEA", "CEA") => authoredAlert("awayBluePuffs", ~options)
    | ("CEB", "CEB") => authoredAlert("betweenPuffs", ~options)
    | _ => authoredAlert("avoidPuffs", ~options)
    }
  | _ => authoredAlert("avoidPuffs", ~options)
  }
  {alerts: [alert]}
}

let rules = (idFor: CriterionActions.idFor) => {
  let cleanRight = idFor("7751")
  let cleanLeft = idFor("7752")
  [
    onCast(
      "soaps-up",
      {abilityId: One(idFor("775A")), source: silkie},
      callout("soapCardinals", ~options=info),
    ),
    onCast("dust-bluster", {abilityId: One(idFor("776C")), source: silkie}, knockback()),
    bindAbility({
      id: "fresh-puff",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("7766")), source: silkie},
      updateState: freshPuff_updateState,
    }),
    bindEffectPosition({
      id: "silken-puff-gain",
      eventKind: GainsEffect,
      match: puffEffects,
      condition: silkenPuffGain_condition,
      delayMs: Fixed(200.0),
      updateState: silkenPuffGain_updateState,
      capture: silkenPuffGain_capture,
      guard: silkenPuffGain_guard,
      request: silkenPuffGain_request,
      postRun: silkenPuffGain_postRun,
    }),
    bindEffect({
      id: "silken-puff-loss",
      eventKind: LosesEffect,
      match: puffEffects,
      condition: silkenPuffLoss_condition,
      updateState: silkenPuffLoss_updateState,
    }),
    onCast("squeaky-clean-right", {abilityId: One(cleanRight), source: silkie}, goLeft()),
    onCast("squeaky-clean-left", {abilityId: One(cleanLeft), source: silkie}, goRight()),
    bindEffect({
      id: "silkie-suds-gain",
      eventKind: GainsEffect,
      match: sudsEffects,
      updateState: silkieSudsGain_updateState,
    }),
    bindEffect({
      id: "silkie-suds-loss",
      eventKind: LosesEffect,
      match: sudsEffects,
      condition: silkieSudsLoss_condition,
      updateState: silkieSudsLoss_updateState,
    }),
    bindAbility({
      id: "first-puff",
      eventKind: StartsUsing,
      match: {abilityId: Many([cleanRight, cleanLeft]), source: silkie},
      condition: firstPuff_condition,
      guard: firstPuff_guard,
      delayMs: Fixed(9000.0),
      postRun: firstPuff_postRun(cleanRight),
    }),
    bindExecution({
      id: "slippery-soap-round",
      eventKind: ActionExecution,
      match: {abilityId: One("79FB")},
      updateState: startSoap,
    }),
    bindAbility({
      id: "slippery-soap-stack",
      eventKind: ActionEffect,
      match: {abilityId: One("79FB"), targetIndex: 0},
      condition: slipperySoapStack_condition,
      postRun: slipperySoapStack_postRun,
    }),
    onCast(
      "slippery-soap-ice",
      {abilityId: One(idFor("775E")), source: silkie},
      callout("soapMoveAround", ~options=info),
      ~condition=slipperySoapIce_condition,
      ~delayMs=Computed(slipperySoapIce_delayMs),
    ),
    bindExecution({
      id: "slippery-soap-after",
      eventKind: ActionExecution,
      match: {abilityId: One(idFor("775E")), source: silkie},
      suppressMs: Fixed(1000.0),
      postRun: slipperySoapAfter_postRun,
    }),
    bindAbility({
      id: "carpet-beater",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("774F")), source: silkie},
      postRun: carpetBeater_postRun,
    }),
    bindAbility({
      id: "soaping-spree",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("7767")), source: silkie},
      postRun: soapingSpree_postRun,
    }),
    onCast(
      "total-wash",
      {abilityId: One(idFor("7750")), source: silkie},
      callout("global.bleedAoe", ~options=info),
    ),
    puffTether({
      id: "second-puff-tether",
      eventKind: Tether,
      match: {source: silkenPuff},
      condition: secondPuffTether_condition,
      postRun: secondPuffTether_postRun,
    }),
    puffTether({
      id: "second-puff-safe",
      eventKind: Tether,
      match: {source: silkenPuff},
      condition: secondPuffSafe_condition,
      delayMs: Fixed(6500.0),
      postRun: secondPuffSafe_postRun,
    }),
    onActionExecution(
      "brim-over",
      {abilityId: One(idFor("776E")), source: ewer},
      callout("avoidEwers"),
      ~suppressMs=1000.0,
    ),
    bindAbility({
      id: "third-puff",
      eventKind: ActionEffect,
      match: {abilityId: One(idFor("776F")), source: ewer, target: silkenPuff},
      delayMs: Fixed(1100.0),
      suppressMs: Fixed(2000.0),
      postRun: thirdPuff_postRun,
    }),
  ]
}

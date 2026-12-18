open EncounterDefinition
module Data = P4sState
module Evidence = PositionEvidence
module Compass = CompassGeometry

type state = Data.state
type thorn = {color: Null.t<float>, thorn: Null.t<Evidence.reference>}
type curtainCapture = {group: int, breaks: int}
type thornContext = {...Data.context, capture: thorn, query: option<Evidence.outcome>}
type curtainContext = {...Data.context, capture: curtainCapture}

let direction8 = CompassGeometry.direction8

let source = Data.source
let info = Data.info
let acts = matchAbility([
  ("6A0C", Data.OneAct),
  ("6EB4", Data.TwoAct),
  ("6EB5", Data.ThreeAct),
  ("6EB6", Data.FourAct),
  ("6EB7", Data.Finale),
  ("6A36", Data.Curtain),
])
let actSpells = acts.keys
let partnerColors = Map.fromArray([
  (Int.toFloat(0x12d), "purplePartner"),
  (Int.toFloat(0x12e), "greenPartner"),
  (Int.toFloat(0x12f), "orangePartner"),
])
let blueColor = Int.toFloat(0x12c)
let purpleColor = Int.toFloat(0x12d)
let thornPosition: Evidence.options = {maxAgeMs: 1500.0}
let thornQuery: Evidence.timing = {maxAgeMs: 750.0, timeoutMs: 750.0}
let center: Compass.point = {x: 100.0, y: 100.0}

let thornOrder = ({event, state, world}: Data.context): decision<state> => {
  let actor = world.actor(Some(event.sourceId)).id
  switch (actor, state.act->Null.toOption) {
  | (Some(actor), Some(act)) if state.safeSpotAct != Null.make(act) =>
    let index = state.thornIds->Array.indexOf(actor)
    let next = {...state, safeSpotAct: Null.make(act)}
    switch (act, index) {
    | (_, index) if index < 0 => {}
    | (OneAct, index) if index < 4 => {}
    | (ThreeAct, index) =>
      let jumpSide = index < 4 ? Data.E : Data.W
      {
        state: {...next, jumpSide: Null.make(jumpSide)},
        alerts: [authoredAlert("global.direction." ++ Data.jumpKey(jumpSide), ~options=info)],
      }
    | (OneAct | TwoAct, index) =>
      let northSouth = act == OneAct ? index < 6 : index < 4
      {
        state: next,
        alerts: [
          authoredAlert(
            "firstSpots",
            ~options={
              ...info,
              values: dict{
                "dir1": northSouth ? "N" : "E",
                "dir2": northSouth ? "S" : "W",
              },
            },
          ),
        ],
      }
    | _ => {}
    }
  | _ => {}
  }
}

let markerFor = (state: state, id) => id->Option.flatMap(id => state.markers->Dict.get(id))

let hasColor = color => color == Null.make(blueColor) || color == Null.make(purpleColor)
let isActFour = (state: state) => state.act == Null.make(Data.FourAct) && !state.actFourCalled
let collectFourthThorn = ({state, event, world}: thornContext) =>
  isActFour(state) && world.player.matches(event.targetId)
let captureThorn = ({state, event, world}: thornContext): thorn => {
  color: markerFor(state, world.actor(Some(event.targetId)).id)->Null.fromOption,
  thorn: world.actor(Some(event.sourceId)).reference,
}
let requestThorn = ({world, capture}: thornContext) =>
  hasColor(capture.color)
    ? Evidence.missingPositionRequest(
        Data.asEvidence(world),
        [capture.thorn],
        thornPosition,
        thornQuery,
      )
    : None
let ownsActFour = ({state}: thornContext) => isActFour(state)

let warnActFour = ({capture, state, world, query}: thornContext): decision<state> => {
  if !hasColor(capture.color) {
    {diagnostic: InsufficientEvidence}
  } else {
    let purple = capture.color == Null.make(purpleColor)
    let key = purple ? "purpleTether" : "blueTether"
    let options: calloutOptions = {
      durationMs: purple ? 12000.0 : 9000.0,
      severity: purple ? Alert : Info,
    }
    let direction =
      Evidence.sample(Data.asEvidence(world), capture.thorn, thornPosition, query)
      ->Option.flatMap(pos => Compass.bearingRadians(center, {x: pos.x, y: pos.y}))
      ->Option.map(direction8)
    let cue = switch direction {
    | None => authoredAlert(key, ~options)
    | Some(dir) => authoredAlert(key ++ "Dir", ~options={...options, values: dict{"dir": dir}})
    }
    {state: {...state, actFourCalled: true}, alerts: [cue]}
  }
}

let newAct = ({state, event, world}: Data.context) => {
  let act = acts.get(event.abilityId)
  // The pinned source takes the final eight active Hesperos actors in actor ID order.
  let active =
    state.hesperosIds->Array.filter(id => world.actor(Some(id)).generation->Option.isSome)
  let thornIds = if act == Some(Data.OneAct) && active->Array.length >= 8 {
    active->Array.sort((left, right) =>
      Float.compare(Data.parseInt(left, 16), Data.parseInt(right, 16))
    )
    active->Array.slice(~start=-8)
  } else {
    state.thornIds
  }
  {
    ...state,
    act: Null.fromOption(act),
    impulses: [],
    markers: Dict.make(),
    safeSpotAct: Null.null,
    actFourCalled: false,
    thornIds,
    curtainGroup: 0,
    curtainBreaks: 0,
  }
}

let recordThorn = ({state, event, world}: Data.context) =>
  switch world.actor(Some(event.id)).id {
  | Some(id) if !(state.hesperosIds->Array.includes(id)) => {
      ...state,
      hesperosIds: state.hesperosIds->Array.concat([id]),
    }
  | _ => state
  }

let recordHeadMarker = ({state, event, world}: Data.context) => {
  let act = state.act->Null.toOption
  let id = world.actor(Some(event.targetId)).id
  switch (id, act, state.markerOffset->Null.toOption) {
  | (None, _, _) => state
  | (_, Some(ThreeAct | FourAct | Finale | Curtain), None) => state
  | (Some(id), act, offset) =>
    let raw = Data.parseInt(event.markerId, 16)
    let initial = act == None ? Int.toFloat(0x00da) : Int.toFloat(0x012f)
    let offset = offset->Option.getOr(raw -. initial)
    let markers = if act == None {
      state.markers
    } else {
      let markers = Dict.copy(state.markers)
      markers->Dict.set(id, raw -. offset)
      markers
    }
    {...state, markerOffset: Null.make(offset), markers}
  }
}

let nearsightFarsight = ({event, world}: Data.context): decision<state> => {
  let key = switch (world.player.isRole("tank"), event.abilityId == "6A26") {
  | (true, true) => "tanksInPartyOut"
  | (false, true) => "partyOutTanksIn"
  | (true, false) => "tanksOutPartyIn"
  | (false, false) => "partyInTanksOut"
  }
  {alerts: [authoredAlert(key)]}
}

let inActTwo = ({state, event, world}: Data.context) =>
  state.act == Null.make(Data.TwoAct) &&
    (world.player.matches(event.sourceId) || world.player.matches(event.targetId))

let warnActTwo = ({state, event, world}: Data.context): decision<state> => {
  let color =
    markerFor(state, world.actor(Some(event.sourceId)).id)->Option.orElse(
      markerFor(state, world.actor(Some(event.targetId)).id),
    )
  switch color->Option.flatMap(color => partnerColors->Map.get(color)) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(key) =>
    let player = world.player.matches(event.sourceId) ? event.target : event.source
    {alerts: [authoredAlert(key, ~options={values: dict{"player": Data.name(player)}})]}
  }
}

let impulse: castMatch = {abilityId: One("6A1C"), source}
let countImpulse = ({state, event}: Data.context) => {
  ...state,
  impulses: NumberedHits.record(state.impulses, Data.executionKey(event)),
}

let warnImpulse = ({state, event}: Data.context): decision<state> =>
  switch NumberedHits.claimPersonal(state.impulses, Data.executionKey(event)) {
  | None => {}
  | Some((impulses, num)) =>
    let cue = authoredAlert("impulse", ~options={durationMs: 22000.0})
    {
      state: {...state, impulses},
      alerts: [cue->withValues(dict{"num": Numeric(Int.toFloat(num))})],
    }
  }

let curtainDebuff = ({state, event, world}: Data.context) =>
  state.act == Null.make(Data.Curtain) && world.player.matches(event.targetId)

let curtainCall = (num, severity) =>
  authoredAlert("curtainGroup", ~options={severity: severity})->withValues(
    dict{"num": Numeric(Int.toFloat(num))},
  )

let warnCurtain = ({state, event}: Data.context): decision<state> => {
  let num = Float.toInt(Math.ceil((event.durationMs -. 2000.0) /. 10000.0))
  {state: {...state, curtainGroup: num}, alerts: [curtainCall(num, num == 1 ? Alarm : Info)]}
}

let inCurtain = ({state}: curtainContext) => state.act == Null.make(Data.Curtain)
let countCurtainBreak = ({state}: curtainContext) => {
  ...state,
  curtainBreaks: state.curtainBreaks + 1,
}
let captureCurtain = ({state}: curtainContext): curtainCapture => {
  group: state.curtainGroup,
  breaks: state.curtainBreaks,
}
let curtainDelay = ({event}: curtainContext) => event.durationMs
let remindCurtain = ({state, capture}: curtainContext): decision<state> => {
  let {group, breaks} = capture
  let remind = group >= 2 && group <= 4 && breaks == 2 * (group - 1)
  {
    state: breaks == 8 ? {...state, curtainGroup: 0, curtainBreaks: 0} : state,
    alerts: remind ? [curtainCall(group, Info)] : [],
  }
}

let rules = [
  onCast("searing-stream", {abilityId: One("6A2D"), source}, aoe()),
  bindAbility({
    id: "aktanthai",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6A0C", "6EB4", "6EB5", "6EB6", "6EB7", "6A36"]), source},
    updateState: newAct,
  }),
  bindCombatantName({
    id: "record-thorn-actors",
    eventKind: AddedCombatant,
    match: {name: source},
    updateState: recordThorn,
  }),
  bindMarkerObserver({
    id: "act-headmarkers",
    eventKind: HeadMarker,
    updateState: recordHeadMarker,
  }),
  bindTether({
    id: "thorn-order",
    eventKind: Tether,
    match: {id: One("00AD"), source},
    postRun: thornOrder,
  }),
  bindAbility({
    id: "nearsight-farsight",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6A26", "6A27"]), source},
    postRun: nearsightFarsight,
  }),
  onCast(
    "demigod-double",
    {abilityId: One("6E78"), source},
    sharedTankBuster(),
    ~condition=CombatContext.shouldWarnForPhysicalTankBuster,
  ),
  bindTether({
    id: "act-two-color-tether",
    eventKind: Tether,
    match: {id: One("00AC")},
    condition: inActTwo,
    postRun: warnActTwo,
  }),
  bindPositionTether({
    id: "act-four-color-tether",
    eventKind: Tether,
    match: {id: Many(["00AC", "00AD"]), source},
    condition: collectFourthThorn,
    capture: captureThorn,
    request: requestThorn,
    guard: ownsActFour,
    task: {policy: KeepPending, cancelOn: {triggerId: One("aktanthai")}},
    postRun: warnActFour,
  }),
  onCast("ultimate-impulse", {abilityId: One("6A2C"), source}, bigAoe()),
  onCast(
    "heart-stake",
    {abilityId: One("6A2B"), source},
    tankBuster(),
    ~condition=CombatContext.shouldWarnForPhysicalTankBuster,
  ),
  onCast(
    "thorn-spread",
    {abilityId: One("6A34"), source},
    callout("thornSpread", ~options={severity: Info}),
  ),
  bindExecution({
    id: "fleeting-impulse-count",
    eventKind: ActionExecution,
    match: impulse,
    updateState: countImpulse,
  }),
  bindAbility({
    id: "fleeting-impulse",
    eventKind: ActionEffect,
    match: impulse,
    condition: Data.personal,
    postRun: warnImpulse,
  }),
  bindEffect({
    id: "curtain-debuff",
    eventKind: GainsEffect,
    match: {effectId: One("AF4")},
    condition: curtainDebuff,
    postRun: warnCurtain,
  }),
  bindEffectPosition({
    id: "curtain-reminder",
    eventKind: GainsEffect,
    match: {effectId: One("B7D")},
    condition: inCurtain,
    suppressMs: Fixed(1000.0),
    updateState: countCurtainBreak,
    capture: captureCurtain,
    delayMs: Computed(curtainDelay),
    guard: inCurtain,
    task: {cancelOn: {triggerId: One("aktanthai")}},
    postRun: remindCurtain,
  }),
  onCast(
    "hells-sting",
    {abilityId: One("6A1E"), source},
    callout("protean", ~options={severity: Info}),
  ),
]

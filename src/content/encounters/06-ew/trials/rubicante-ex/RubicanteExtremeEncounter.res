open EncounterDefinition
module Data = RubicanteExtremeState

type player = {matches: string => bool, role: unit => option<string>, isRole: string => bool}
type actor = {id: option<string>, role: unit => option<string>}
type world = {player: player, actor: option<string> => actor}
type brandEvent = {targetId: string, effectId: string, target: string}
type brandContext = {state: Data.state, event: brandEvent, world: world}
type marker = {markerId: string, targetId: string}
type markerContext = {state: Data.state, event: marker, world: world}
type playerContext = {state: Data.state, world: world}
type clawHit = {state: Data.state, event: targetEvent, world: world}
type mapLocation = {location: abilities}
type markerObserver = {
  id: string,
  eventKind: markerEvent,
  postRun: markerContext => decision<Data.state>,
}

external bindMapLocation: decisionRule<
  mapEffect,
  mapLocation,
  Data.mapContext,
  Data.state,
> => trigger = "%identity"
external observeMarkers: markerObserver => trigger = "%identity"
@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let boss = Data.boss
let cast = castFrom(boss)
let info = {severity: Info}
let markerAnchor = Int.toFloat(0x156)
let dualfireMarker = Int.toFloat(0xe6)
let firstClaw = Int.toFloat(0x4f)
let intercardinalFlags = Set.fromArray(["02000200", "00200020", "00020002", "00800080"])

let stackRole = (state: Data.state) => {
  let marks = state.brandMarks->Dict.valuesToArray
  let flares =
    marks
    ->Array.filterMap(mark => mark.effect == Data.Flare ? Some(mark.role) : None)
    ->Set.fromArray
  let stacks = role =>
    marks->Array.some(mark => mark.effect == Data.Stack && mark.role == Null.make(role))
  if flares->Set.size != 1 || flares->Set.has(Null.null) {
    None
  } else if flares->Set.has(Null.make("dps")) && stacks("support") {
    Some("supportsStack")
  } else if flares->Set.has(Null.make("support")) && stacks("dps") {
    Some("dpsStack")
  } else {
    None
  }
}

let brandDebuff = ({state, event, world}: brandContext) =>
  switch world.actor(Some(event.targetId)).id {
  | None => state
  | Some(id) =>
    let onYou = world.player.matches(id)
    let job = onYou ? world.player.role() : world.actor(Some(id)).role()
    let role = switch job {
    | Some("tank" | "healer") => Null.make("support")
    | _ => Null.fromOption(job)
    }
    let isStack = event.effectId == "D9C"
    let brandMarks = Dict.copy(state.brandMarks)
    brandMarks->Dict.set(id, {effect: isStack ? Data.Stack : Data.Flare, role})
    {
      ...state,
      stackTarget: isStack ? Null.make({Data.name: event.target, onYou}) : state.stackTarget,
      hasFlare: state.hasFlare || (!isStack && onYou),
      brandMarks,
    }
  }

let prepareBrand = ({state, event}: Data.mapContext): decision<Data.state> => {
  let position = intercardinalFlags->Set.has(event.flags) ? Data.Intercardinal : Data.Cardinal
  let assignment = state.hasFlare ? "flare" : "stack"
  let alerts = [
    authoredAlert(
      "brandCall",
      ~options={
        values: dict{
          "position": Data.safeKey(position),
          "assignment": assignment,
        },
      },
    ),
  ]
  stackRole(state)->Option.forEach(roles => alerts->Array.push(silentAlert(roles, info)))
  {state: {...state, firstSafe: Null.make(position)}, alerts}
}

let brandImpact = ({state}: Data.context): decision<Data.state> => {
  let warning = if state.hasFlare {
    let key = switch state.firstSafe->Null.toOption {
    | Some(Cardinal) => "outIntercard"
    | Some(Intercardinal) => "outCardinal"
    | None => "global.getOut"
    }
    authoredAlert(key)
  } else {
    switch state.stackTarget->Null.toOption {
    | Some({onYou: true}) => authoredAlert("global.stackOnYou")
    | Some({name}) if name != "" =>
      authoredAlert("global.stackOnPlayer", ~options={values: dict{"player": name}})
    | _ => authoredAlert("global.stackMarker")
    }
  }
  {alerts: [warning]}
}

let observeMarker = ({state, event, world}: markerContext): decision<Data.state> => {
  let raw = parseInt(event.markerId, 16)
  switch state.markerOffset->Null.toOption {
  | None => {state: {...state, markerOffset: Null.make(raw -. markerAnchor)}}
  | Some(offset) if world.player.matches(event.targetId) =>
    let marker = raw -. offset
    if marker == dualfireMarker {
      {state: {...state, dualfireOnYou: true}, alerts: [authoredAlert("global.tankCleaveOnYou")]}
    } else {
      let number = marker -. firstClaw +. 1.0
      if number < 1.0 || number > 8.0 {
        {}
      } else {
        let key = number <= 6.0 ? "clawOrder" : "clawOrderTether"
        let durationMs = 8300.0 +. (number -. 1.0) *. 2000.0
        let warning =
          authoredAlert(key, ~options={durationMs: durationMs})->withValues(
            dict{"number": Numeric(number)},
          )
        {state: {...state, clawNumber: Null.make(number), clawCount: 0}, alerts: [warning]}
      }
    }
  | _ => {}
  }
}

let countClaw = ({state}: Data.context): decision<Data.state> => {
  let number = state.clawCount + 1
  {
    state: {...state, clawCount: number},
    alerts: [
      silentAlert("clawCounter", {...info, durationMs: 1000.0})->withValues(
        dict{
          "number": Numeric(Int.toFloat(number)),
        },
      ),
    ],
  }
}

let rules = [
  cast("inferno-raidwide", One("7D2C"), aoe()),
  cast("inferno-spread", One("7D0F"), spread()),
  cast("shattering-heat", One("7D2D"), tankBuster({})),
  bindAbility({
    id: "spike-of-flame",
    eventKind: StartsUsing,
    match: {abilityId: One("7D02"), source: boss},
    condition: isTarget,
    response: spread(),
  }),
  bindAbility({
    id: "fourfold-flame",
    eventKind: StartsUsing,
    match: {abilityId: One("7D03"), source: boss},
    suppressMs: Fixed(5000.0),
    alert: authoredAlert("global.healerGroups", ~options=info),
  }),
  bindAbility({
    id: "twinfold-flame",
    eventKind: StartsUsing,
    match: {abilityId: One("7D04"), source: boss},
    suppressMs: Fixed(5000.0),
    alert: authoredAlert("partnerStacks", ~options=info),
  }),
  cast("radial-flagration", One("7CFE"), callout("protean")),
  bindTether({
    id: "ghastly-wind",
    eventKind: Tether,
    match: {id: One("00C0")},
    condition: isTarget,
    alert: authoredAlert("faceOut"),
  }),
  bindTether({
    id: "shattering-heat-tether",
    eventKind: Tether,
    match: {id: One("0054")},
    suppressMs: Fixed(15000.0),
    alert: authoredAlert("tankTethers", ~options=info),
  }),
  bindAbility({
    id: "blazing-rapture",
    eventKind: StartsUsing,
    match: {abilityId: One("7D07"), source: boss},
    delayMs: Fixed(4000.0),
    response: bigAoe(),
  }),
  bindEffect({
    id: "flamespire-brand-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["D9B", "D9C"])},
    updateState: brandDebuff,
  }),
  bindMapLocation({
    id: "flamespire-brand-preparation",
    eventKind: MapEffect,
    match: {location: One("04")},
    suppressMs: Fixed(15000.0),
    postRun: prepareBrand,
  }),
  bindAbility({
    id: "flamespire-brand-first-impact",
    eventKind: ActionEffect,
    match: {abilityId: One("7D18"), source: boss},
    suppressMs: Fixed(5000.0),
    postRun: brandImpact,
  }),
  bindAbility({
    id: "flamespire-brand-second-impact",
    eventKind: ActionEffect,
    match: {abilityId: One("7D1C"), source: boss},
    suppressMs: Fixed(5000.0),
    updateState: ({state}: Data.context) => {
      ...state,
      stackTarget: Null.null,
      hasFlare: false,
      brandMarks: Dict.make(),
      firstSafe: Null.null,
    },
    response: spread(),
  }),
  cast("scalding-signal", One("7D24"), callout("outAndProtean")),
  cast("scalding-ring", One("7D25"), callout("inAndProtean")),
  cast("sweeping-spread", One("7D20"), callout("spreadBehind")),
  cast("sweeping-stack", One("7D21"), callout("stackBehind", ~options=info)),
  observeMarkers({id: "headmarker", eventKind: HeadMarker, postRun: observeMarker}),
  bindAbility({
    id: "dualfire",
    eventKind: StartsUsing,
    match: {abilityId: One("7D2E"), source: boss},
    postRun: ({state, world}: playerContext) => {
      let key = world.player.isRole("healer") ? "tankBusterCleaves" : "global.avoidTankCleaves"
      {
        state: {...state, dualfireOnYou: false},
        alerts: state.dualfireOnYou ? [] : [authoredAlert(key, ~options=info)],
      }
    },
  }),
  bindExecution({
    id: "flamespire-claw-progress",
    eventKind: ActionExecution,
    match: {abilityId: One("7D29"), source: boss},
    postRun: countClaw,
  }),
  bindAbility({
    id: "flamespire-claw-move",
    eventKind: ActionEffect,
    match: {abilityId: One("7E73"), source: boss},
    condition: ({state, event, world}: clawHit) =>
      state.clawCount < 7 &&
      Null.make(Int.toFloat(state.clawCount)) == state.clawNumber &&
      world.player.matches(event.targetId),
    alert: authoredAlert("getTether", ~options=info),
  }),
]

let encounter = define({
  id: "ew-trial-rubicante-ex",
  zoneId: Zone("448"),
  initialState: Data.initialState,
  triggers: RubicanteExtremeOrdeal.rules->Array.concat(rules),
})

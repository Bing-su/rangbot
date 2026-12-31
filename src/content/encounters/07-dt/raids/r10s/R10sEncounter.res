open EncounterDefinition
module Fight = R10sState
type context = Fight.context
type state = Fight.state
let initialState = Fight.initialState
let snakingTriggers = R10sSnaking.rules
let waveTriggers = R10sWaves.rules

let phaseOrder: array<Fight.phase> = [One, Snaking, ArenaSplit, XtremeSnaking]
let splitCast = "B5D4"
let splitHit = "B5BF"
let phases = matchAbility([
  ("B381", Fight.Snaking),
  (splitCast, Fight.ArenaSplit),
  (splitHit, Fight.ArenaSplit),
  ("B5AE", Fight.XtremeSnaking),
])
let observePhase = ({event, state}: context) =>
  switch phases.get(event.abilityId) {
  | Some(phase) if phaseOrder->Array.indexOf(phase) > phaseOrder->Array.indexOf(state.phase) => {
      ...state,
      phase,
    }
  | _ => state
  }

let dare: abilitySourceMatch = {
  abilityId: Many(["B5B8", "B5B9"]),
  sources: Many(["Red Hot", "Deep Blue"]),
}
type dareContext = {state: state, nowMs: float}

// Count cast rows, including two identical rows. The first cast sets both deadlines.
let acceptDare = ({state, nowMs}: dareContext) =>
  switch state.dare {
  | Ready | Solo(_) => true
  | Double(_) => false
  | ClosedUntil(nextMs) => nowMs >= nextMs
  }

let collectDare = ({state, nowMs}: dareContext) => {
  let dare: Fight.dare = switch state.dare {
  | Solo(nextMs) => Double(nextMs)
  | Ready | ClosedUntil(_) => Solo(nowMs +. 1000.0)
  | Double(_) => state.dare
  }
  {...state, dare}
}

let warnDare = ({state}: dareContext): decision<state> =>
  switch state.dare {
  | Solo(nextMs) =>
    announce("global.aoe", ~state={...state, dare: ClosedUntil(nextMs)}, ~options=info)
  | Double(nextMs) =>
    announce(
      "global.bigAoe",
      ~state={...state, dare: ClosedUntil(nextMs)},
      ~options={severity: Alert},
    )
  | Ready | ClosedUntil(_) => {diagnostic: InsufficientEvidence}
  }

let flameFloaterOrder_postRun = ({event}: context): decision<state> => {
  alerts: [authoredAlert("baitOrder" ++ event.effectId, ~options=info)],
}
let localTarget = ({event, world}: context) => world.player.matches(event.targetId)
let alleyOopInfernoSpread_condition = localTarget
let alleyOopInfernoSpread_postRun = ({state, world}: context): decision<state> =>
  if state.phase != XtremeSnaking {
    {alerts: [authoredAlert("global.spread", ~options=info)]}
  } else if !Fight.knownJob(world.player) {
    {diagnostic: InsufficientEvidence}
  } else {
    let tank = world.player.isRole("tank")
    {
      alerts: [
        authoredAlert(
          tank ? "finalSpreadBuster" : "finalSpreadStack",
          ~options={severity: tank ? Info : Alert},
        ),
      ],
    }
  }

let cutbackBlaze_condition = ({state}: context) =>
  state.snakingDebuff->Null.toOption != Some(Fight.Water)
let pyrotationStack_postRun = ({event, state, world}: context): decision<state> => {
  let final = state.phase == XtremeSnaking
  if final && !Fight.knownJob(world.player) {
    {diagnostic: InsufficientEvidence}
  } else if final && world.player.isRole("tank") {
    {}
  } else {
    let target = if world.player.matches(event.targetId) {
      "Self"
    } else if event.target == "" {
      "Marker"
    } else {
      "Target"
    }
    let key = "pyrotation" ++ (final ? "Final" : "") ++ target
    {alerts: [authoredAlert(key, ~options={values: dict{"player": event.target}})]}
  }
}

let takeOff = matchCounts([
  ("3ED", #HealerGroups),
  ("3EE", #Spread),
  ("3EF", #WaterStack),
  ("3F0", #AvoidWater),
])
let sickestTakeOffDebuff_postRun = ({event, state}: context): decision<state> => {
  let key = switch takeOff.require(event.count) {
  | #HealerGroups => "global.healerGroups"
  | #Spread => "global.spread"
  | #AvoidWater =>
    state.snakingDebuff->Null.toOption == Some(Fight.Fire) ? "avoidWaterPlayers" : "global.spread"
  | #WaterStack => "waterStack"
  }
  {alerts: [authoredAlert(key, ~options={...info, durationMs: 9000.0})]}
}

let fire = ({state}: context) => state.snakingDebuff->Null.toOption == Some(Fight.Fire)
let alleyOop = matchAbility([("B5E0", #Reverse), ("B5DD", #DoubleDip)])
let alleyAttack: executionMatch = {abilityId: Many(alleyOop.keys), source: "Deep Blue"}
let alleyOopFirstHit_condition = context => !fire(context)
let alleyOopFirstHit_postRun = ({event, state}: context): decision<state> => {
  let reverse = alleyOop.require(event.abilityId) == #Reverse
  let key = switch state.phase {
  | ArenaSplit => reverse ? "splitReverse" : "splitDoubleDip"
  | Snaking => "proteanMove"
  | _ => reverse ? "proteanStay" : "proteanMove"
  }
  let durationMs = state.phase == ArenaSplit ? 8000.0 : 3000.0
  {alerts: [authoredAlert(key, ~options={...info, durationMs})]}
}
let alleyOopSecondHit_condition = (context: context) =>
  !fire(context) && context.state.phase != ArenaSplit
let alleyOopSecondHit_postRun = ({event, state}: context): decision<state> => {
  let move = state.phase == Snaking || alleyOop.require(event.abilityId) == #DoubleDip
  {alerts: [authoredAlert(move ? "moveAway" : "stay", ~options=info)]}
}
let xtremeSpectacular_delayMs = ({event}: context) => event.castTimeMs
let deepImpact_condition = alleyOopFirstHit_condition
let deepImpact_postRun = ({state, world}: context): decision<state> => {
  if !Fight.knownJob(world.player) {
    {diagnostic: InsufficientEvidence}
  } else {
    let tank = world.player.isRole("tank")
    if !tank && state.phase == XtremeSnaking {
      {}
    } else {
      {alerts: [authoredAlert(tank ? "baitBlueBuster" : "beNearBlue", ~options=info)]}
    }
  }
}
let hotAerial_condition = fire
let waveTethers = matchMarkers([("027C", "redTether"), ("027B", "blueTether")])
let xtremeWaveTethers_postRun = ({event}: context): decision<state> => {
  alerts: [authoredAlert(waveTethers.require(event.markerId), ~options=info)],
}

let rules =
  [
    observeCastAndExecution({
      id: "phase-tracker",
      source: "Red Hot",
      castAbilityId: Many(phases.keys->Array.filter(id => id != splitHit)),
      actionAbilityId: Many(phases.keys->Array.filter(id => id != splitCast)),
      updateState: observePhase,
    }),
    bindAbilitySources({
      id: "divers-dare",
      eventKind: StartsUsing,
      match: dare,
      condition: acceptDare,
      updateState: collectDare,
      delayMs: Fixed(100.0),
      task: {policy: KeepPending},
      postRun: warnDare,
    }),
  ]
  ->Array.concat(snakingTriggers)
  ->Array.concat(waveTriggers)
  ->Array.concat([
    onHeadMarker("hot-impact", One("0103"), sharedTankBuster()),
    bindEffect({
      id: "flame-floater-order",
      eventKind: GainsEffect,
      match: {effectId: Many(["BBC", "BBD", "BBE", "D7B"])},
      condition: localTarget,
      postRun: flameFloaterOrder_postRun,
    }),
    onGainsEffect(
      "flame-floater-hot-aerial-move",
      {effectId: One("B79")},
      callout("moveAway", ~options=info),
      ~condition=localTarget,
    ),
    bindMarker({
      id: "alley-oop-inferno-spread",
      eventKind: HeadMarker,
      match: {markerId: One("0294")},
      condition: alleyOopInfernoSpread_condition,
      postRun: alleyOopInfernoSpread_postRun,
    }),
    onCast(
      "cutback-blaze",
      {abilityId: One("B5C9"), source: "Red Hot"},
      callout("cutbackBlaze", ~options=info),
      ~condition=cutbackBlaze_condition,
    ),
    bindMarker({
      id: "pyrotation-stack",
      eventKind: HeadMarker,
      match: {markerId: One("029A")},
      postRun: pyrotationStack_postRun,
    }),
    bindCountedEffect({
      id: "sickest-take-off-debuff",
      eventKind: GainsEffect,
      match: {effectId: One("808"), count: Many(takeOff.keys)},
      postRun: sickestTakeOffDebuff_postRun,
    }),
    bindAbility({
      id: "alley-oop-first-hit",
      eventKind: StartsUsing,
      match: asCastMatch(alleyAttack),
      condition: alleyOopFirstHit_condition,
      postRun: alleyOopFirstHit_postRun,
    }),
    bindExecution({
      id: "alley-oop-second-hit",
      eventKind: ActionExecution,
      match: alleyAttack,
      condition: alleyOopSecondHit_condition,
      postRun: alleyOopSecondHit_postRun,
    }),
    onCast(
      "xtreme-spectacular",
      {abilityId: One("B5D9"), source: "Red Hot"},
      callout("xtremeSpectacular"),
      ~delayMs=Computed(xtremeSpectacular_delayMs),
    ),
    bindAbility({
      id: "deep-impact",
      eventKind: StartsUsing,
      match: {abilityId: One("B5B7"), source: "Deep Blue"},
      condition: deepImpact_condition,
      postRun: deepImpact_postRun,
    }),
    onCast(
      "hot-aerial",
      {abilityId: One("B5C4"), source: "Red Hot"},
      callout("baitHotAerial", ~options=info),
      ~condition=hotAerial_condition,
    ),
    onCast(
      "deep-aerial-tower",
      {abilityId: One("B5E3"), source: "Deep Blue"},
      callout("getTower", ~options=info),
    ),
    bindMarker({
      id: "xtreme-wave-tethers",
      eventKind: HeadMarker,
      match: {markerId: Many(waveTethers.keys)},
      condition: localTarget,
      postRun: xtremeWaveTethers_postRun,
    }),
    onCast(
      "flame-floater-split",
      {abilityId: One(splitCast), source: "Red Hot"},
      callout("flameFloaterSplit"),
    ),
  ])

let encounter = define({
  id: "dt-raid-r10s",
  zoneId: Zone("52B"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})

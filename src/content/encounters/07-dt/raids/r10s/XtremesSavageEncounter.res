open EncounterDefinition
module Fight = XtremesSavageState
type context = Fight.context
type state = Fight.state
let initialState = Fight.initialState
let snakingTriggers = XtremesSavageSnaking.rules
let waveTriggers = XtremesSavageWaves.rules
let info = {severity: Info}

let phaseOrder: array<Fight.phase> = [One, Snaking, ArenaSplit, XtremeSnaking]
let phases: Map.t<string, Fight.phase> = Map.fromArray([
  ("B381", Fight.Snaking),
  ("B5D4", Fight.ArenaSplit),
  ("B5BF", Fight.ArenaSplit),
  ("B5AE", Fight.XtremeSnaking),
])
let observePhase = ({event, state}: context) =>
  switch phases->Map.get(event.abilityId) {
  | Some(phase) if phaseOrder->Array.indexOf(phase) > phaseOrder->Array.indexOf(state.phase) => {
      ...state,
      phase,
    }
  | _ => state
  }

let diversDareCollect_updateState = ({state}: context) => {...state, dareCount: state.dareCount + 1}
let diversDare_postRun = ({state}: context): decision<state> => {
  let solo = state.dareCount == 1
  {
    state: {...state, dareCount: 0},
    alerts: [
      authoredAlert(
        solo ? "global.aoe" : "global.bigAoe",
        ~options={severity: solo ? Info : Alert},
      ),
    ],
  }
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

let sickestTakeOffDebuff_postRun = ({event, state}: context): decision<state> => {
  let key = switch event.count {
  | "3ED" => "global.healerGroups"
  | "3EE" => "global.spread"
  | "3F0" =>
    state.snakingDebuff->Null.toOption == Some(Fight.Fire) ? "avoidWaterPlayers" : "global.spread"
  | _ => "waterStack"
  }
  {alerts: [authoredAlert(key, ~options={...info, durationMs: 9000.0})]}
}

let fire = ({state}: context) => state.snakingDebuff->Null.toOption == Some(Fight.Fire)
let alleyOopFirstHit_condition = context => !fire(context)
let alleyOopFirstHit_postRun = ({event, state}: context): decision<state> => {
  let reverse = event.abilityId == "B5E0"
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
  let move = state.phase == Snaking || event.abilityId == "B5DD"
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
let xtremeWaveTethers_condition = localTarget
let xtremeWaveTethers_postRun = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.markerId == "027C" ? "redTether" : "blueTether", ~options=info)],
}

let rules =
  [
    bindAbility({
      id: "phase-tracker",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B381", "B5D4", "B5AE"]), source: "Red Hot"},
      updateState: observePhase,
    }),
    bindAbility({
      id: "phase-recovery",
      eventKind: ActionEffect,
      match: {abilityId: Many(["B381", "B5BF", "B5AE"]), source: "Red Hot"},
      updateState: observePhase,
    }),
    bindAbilitySources({
      id: "divers-dare-collect",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B5B8", "B5B9"]), sources: Many(["Red Hot", "Deep Blue"])},
      updateState: diversDareCollect_updateState,
    }),
    bindAbilitySources({
      id: "divers-dare",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B5B8", "B5B9"]), sources: Many(["Red Hot", "Deep Blue"])},
      delayMs: Fixed(100.0),
      suppressMs: Fixed(1000.0),
      postRun: diversDare_postRun,
    }),
  ]
  ->Array.concat(snakingTriggers)
  ->Array.concat(waveTriggers)
  ->Array.concat([
    bindMarker({
      id: "hot-impact",
      eventKind: HeadMarker,
      match: {markerId: One("0103")},
      response: sharedTankBuster(),
    }),
    bindEffect({
      id: "flame-floater-order",
      eventKind: GainsEffect,
      match: {effectId: Many(["BBC", "BBD", "BBE", "D7B"])},
      condition: localTarget,
      postRun: flameFloaterOrder_postRun,
    }),
    bindEffect({
      id: "flame-floater-hot-aerial-move",
      eventKind: GainsEffect,
      match: {effectId: One("B79")},
      condition: localTarget,
      alert: authoredAlert("moveAway", ~options={severity: Info}),
    }),
    bindMarker({
      id: "alley-oop-inferno-spread",
      eventKind: HeadMarker,
      match: {markerId: One("0294")},
      condition: alleyOopInfernoSpread_condition,
      postRun: alleyOopInfernoSpread_postRun,
    }),
    bindAbility({
      id: "cutback-blaze",
      eventKind: StartsUsing,
      match: {abilityId: One("B5C9"), source: "Red Hot"},
      condition: cutbackBlaze_condition,
      alert: authoredAlert("cutbackBlaze", ~options={severity: Info}),
    }),
    bindMarker({
      id: "pyrotation-stack",
      eventKind: HeadMarker,
      match: {markerId: One("029A")},
      postRun: pyrotationStack_postRun,
    }),
    bindCountedEffect({
      id: "sickest-take-off-debuff",
      eventKind: GainsEffect,
      match: {effectId: One("808"), count: Many(["3ED", "3EE", "3EF", "3F0"])},
      postRun: sickestTakeOffDebuff_postRun,
    }),
    bindAbility({
      id: "alley-oop-first-hit",
      eventKind: StartsUsing,
      match: {abilityId: Many(["B5E0", "B5DD"]), source: "Deep Blue"},
      condition: alleyOopFirstHit_condition,
      postRun: alleyOopFirstHit_postRun,
    }),
    bindAbility({
      id: "alley-oop-second-hit",
      eventKind: ActionEffect,
      match: {abilityId: Many(["B5E0", "B5DD"]), source: "Deep Blue"},
      condition: alleyOopSecondHit_condition,
      postRun: alleyOopSecondHit_postRun,
    }),
    bindAbility({
      id: "xtreme-spectacular",
      eventKind: StartsUsing,
      match: {abilityId: One("B5D9"), source: "Red Hot"},
      delayMs: Computed(xtremeSpectacular_delayMs),
      alert: authoredAlert("xtremeSpectacular"),
    }),
    bindAbility({
      id: "deep-impact",
      eventKind: StartsUsing,
      match: {abilityId: One("B5B7"), source: "Deep Blue"},
      condition: deepImpact_condition,
      postRun: deepImpact_postRun,
    }),
    bindAbility({
      id: "hot-aerial",
      eventKind: StartsUsing,
      match: {abilityId: One("B5C4"), source: "Red Hot"},
      condition: hotAerial_condition,
      alert: authoredAlert("baitHotAerial", ~options={severity: Info}),
    }),
    bindAbility({
      id: "deep-aerial-tower",
      eventKind: StartsUsing,
      match: {abilityId: One("B5E3"), source: "Deep Blue"},
      alert: authoredAlert("getTower", ~options={severity: Info}),
    }),
    bindMarker({
      id: "xtreme-wave-tethers",
      eventKind: HeadMarker,
      match: {markerId: Many(["027C", "027B"])},
      condition: xtremeWaveTethers_condition,
      postRun: xtremeWaveTethers_postRun,
    }),
    bindAbility({
      id: "flame-floater-split",
      eventKind: StartsUsing,
      match: {abilityId: One("B5D4"), source: "Red Hot"},
      alert: authoredAlert("flameFloaterSplit"),
    }),
  ])

let encounter = define({
  id: "dt-raid-r10s",
  zoneId: Zone("52B"),
  resetOn: [actorControlReset(One("4000000F"))],
  initialState,
  triggers: rules,
})

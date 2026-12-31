open EncounterDefinition
open! SouthHornState
module Rules = SouthHornRules

let magitaur = "Magitaur"
let luminousLance = "Luminous Lance"
type daggers = Letters | Numbers
let daggerPattern = y =>
  switch y {
  | Compass.Measured(y) if (y > -691.0 && y < -688.0) || (y > -643.0 && y < -640.0) => Some(Letters)
  | Compass.Measured(y) if (y > -660.0 && y < -657.0) || (y > -707.0 && y < -704.0) => Some(Numbers)
  | _ => None
  }

let tankBaits = matchAbility([("A241", "magitaurTanksNear"), ("A242", "magitaurTanksFar")])
let criticalBlows = matchAbility([("A247", #Out), ("A24B", #In)])
let canisters = matchAbility([
  ("A25A", "magitaurYellowCanisters"),
  ("A25B", "magitaurBlueCanisters"),
])

let magitaurAutoAttackBait_postRun = ({event}: context) =>
  announce(tankBaits.require(event.abilityId))
let magitaurDaggerFormation_condition = ({event}: context) => daggerPattern(event.y)->Option.isSome
let magitaurDaggerFormation_postRun = ({event, context}: context): decision<state> => {
  let letters = daggerPattern(event.y) == Some(Letters)
  if context.options.magitaurDaggers == "bap" {
    announce(letters ? "daggersStartLetters" : "daggersStartNumbers", ~options=info)
  } else if letters {
    {
      alerts: [
        authoredAlert("daggersFlipped", ~options={...info, speechKey: "daggersFlippedSpeech"}),
      ],
    }
  } else {
    announce("daggersY", ~options=info)
  }
}
let magitaurCriticalBlow_postRun = ({event, state, nowMs}: context): decision<state> => {
  if criticalBlows.require(event.abilityId) == #Out {
    announce("magitaurOut")
  } else {
    switch state.rune->Null.toOption {
    | Some(rune)
      if rune.anticipatedLanceblow && nowMs -. rune.startedAtMs < SouthRuneAxe.secondHitFromMs => {
        state: SouthRuneAxe.updateRune(state, {...rune, anticipatedLanceblow: false}),
      }
    | _ => announce("magitaurIn")
    }
  }
}
let magitaurForkedFury_postRun = ({world}: context) =>
  switch world.player.role() {
  | None => announce("magitaurFury")
  | Some("tank") => announce("magitaurFuryTank")
  | Some(_) => announce("magitaurFuryParty")
  }
let magitaurCanisterColor_postRun = ({event}: context) =>
  announce(canisters.require(event.abilityId), ~options=info)
let magitaurCanisterRaidwide_delayMs = Rules.beforeCastEnds(5000.0)
let resetLance = ({state}: context) => {...state, lancelight: initialLancelight()}
let magitaurLancepointPrey_postRun = ({event}: context): decision<state> => {
  let durationMs = event.durationMs
  let key = if durationMs < 18000.0 {
    "lanceStackShort"
  } else if durationMs < 26000.0 {
    "lanceStackMedium"
  } else {
    "lanceStackLong"
  }
  {alerts: [authoredAlert(key, ~options={...info, durationMs})]}
}
let magitaurHolyIv_condition = ({state}: context) => state.lancelight.holyIvHits < 3
let magitaurHolyIv_updateState = ({state}: context) => {
  let holyIvHits = state.lancelight.holyIvHits + 1
  // Holy IV coincides with pulses 3, 7 and 11. The paired pulse can still arrive.
  let pulses = max(state.lancelight.pulses, holyIvHits * 4 - 2)
  {...state, lancelight: {pulses, holyIvHits}}
}

let magitaurLancelight_condition = ({state}: context) => state.lancelight.pulses < 12
let magitaurLancelight_postRun = ({state}: context): decision<state> => {
  let pulses = state.lancelight.pulses + 1
  let alerts = switch pulses {
  | 1 => [authoredAlert("lanceNortheastOff", ~options=info)]
  | 4 => [authoredAlert("lanceNortheastOn", ~options=info)]
  | 5 => [authoredAlert("lanceSouthOff", ~options=info)]
  | 8 => [authoredAlert("lanceSouthOn", ~options=info)]
  | 9 => [authoredAlert("lanceNorthwestOff", ~options=info)]
  | 12 => [authoredAlert("magitaurOut", ~options={severity: Alert})]
  | _ => []
  }
  {state: {...state, lancelight: {...state.lancelight, pulses}}, alerts}
}

let rules = [
  onCast("magitaur-unsealed-aura", {source: magitaur, abilityId: One("A264")}, aoe()),
  bindExecution({
    id: "magitaur-auto-attack-bait",
    eventKind: ActionExecution,
    match: {source: magitaur, abilityId: Many(tankBaits.keys)},
    postRun: magitaurAutoAttackBait_postRun,
  }),
  bindCastExtra({
    id: "magitaur-dagger-formation",
    eventKind: StartsUsingExtra,
    match: {id: One("A261")},
    condition: magitaurDaggerFormation_condition,
    suppressMs: Fixed(1000.0),
    postRun: magitaurDaggerFormation_postRun,
  }),
  bindAbility({
    id: "magitaur-critical-blow",
    eventKind: StartsUsing,
    match: {source: magitaur, abilityId: Many(criticalBlows.keys)},
    postRun: magitaurCriticalBlow_postRun,
  }),
  bindAbility({
    id: "magitaur-forked-fury",
    eventKind: StartsUsing,
    match: {source: magitaur, abilityId: One("A265")},
    postRun: magitaurForkedFury_postRun,
  }),
  bindAbility({
    id: "magitaur-canister-color",
    eventKind: StartsUsing,
    match: {source: magitaur, abilityId: Many(canisters.keys)},
    postRun: magitaurCanisterColor_postRun,
  }),
  onCast(
    "magitaur-canister-raidwide",
    {source: magitaur, abilityId: Many(canisters.keys)},
    aoe(),
    ~delayMs=Computed(magitaurCanisterRaidwide_delayMs),
  ),
  onActionExecution(
    "magitaur-staff-line-stack",
    {source: magitaur, abilityId: One("A25E")},
    callout("magitaurStaffLineStack"),
    ~delayMs=8500.0,
    ~suppressMs=1000.0,
  ),
  bindSystemLog({
    id: "magitaur-room-seal",
    eventKind: SystemLogMessage,
    match: {id: One("7DC"), param1: One("1453")},
    updateState: resetLance,
  }),
  bindExecution({
    id: "magitaur-holy-lance",
    eventKind: ActionExecution,
    match: {source: magitaur, abilityId: One("A255")},
    suppressMs: Fixed(1000.0),
    updateState: resetLance,
  }),
  bindEffect({
    id: "magitaur-lancepoint-prey",
    eventKind: GainsEffect,
    match: {effectId: One("10F2")},
    condition: you,
    suppressMs: Fixed(34000.0),
    postRun: magitaurLancepointPrey_postRun,
  }),
  bindExecutionSources({
    id: "magitaur-holy-iv",
    eventKind: ActionExecution,
    match: {sources: Many([magitaur, luminousLance]), abilityId: One("A257")},
    suppressMs: Fixed(1000.0),
    condition: magitaurHolyIv_condition,
    updateState: magitaurHolyIv_updateState,
  }),
  bindExecution({
    id: "magitaur-lancelight",
    eventKind: ActionExecution,
    match: {source: luminousLance, abilityId: One("A256")},
    condition: magitaurLancelight_condition,
    suppressMs: Fixed(1000.0),
    postRun: magitaurLancelight_postRun,
  }),
]

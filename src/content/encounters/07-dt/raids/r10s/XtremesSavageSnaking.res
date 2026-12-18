open EncounterDefinition
module Fight = XtremesSavageState
type state = Fight.state
type context = Fight.context

let snakingFlags: Map.t<string, Fight.snaking> = Map.fromArray([
  ("00020001", {Fight.element: Water, mechanic: Protean}),
  ("00200010", {Fight.element: Water, mechanic: Stack}),
  ("00800040", {Fight.element: Water, mechanic: Buster}),
  ("02000100", {Fight.element: Fire, mechanic: Protean}),
  ("08000400", {Fight.element: Fire, mechanic: Stack}),
  ("20001000", {Fight.element: Fire, mechanic: Buster}),
])
let openingRounds = 4

let advanceRound = (round, snaking: Fight.snaking, phase: Fight.phase) =>
  switch round {
  // Firesnaking follows all four opening map rounds. Shorter histories are incomplete.
  | Some(round) if phase != One && round < openingRounds => None
  // Later busters interrupt the healer/melee/ranged swap order without advancing it.
  | Some(round)
    if snaking.element == Fire && (round < openingRounds || snaking.mechanic != Buster) =>
    Some(round + 1)
  | _ => round
  }

let swapRole = (round, mechanic: Fight.mechanic) =>
  switch (mechanic, round - openingRounds) {
  | (Buster, _) => "tank"
  | (_, 1) => "healer"
  | (_, 2) => "melee"
  | _ => "ranged"
  }

let snakingOpeningCast_condition = ({state}: context) => state.phase == One && !state.snakingStarted
let snakingOpeningCast_updateState = ({state}: context) => {...state, snakingRound: Null.make(0)}
let snakingOpeningAction_condition = snakingOpeningCast_condition
let snakingOpeningAction_updateState = snakingOpeningCast_updateState

let snakingFlags_postRun = ({event, state, world}: context): decision<state> =>
  switch snakingFlags->Map.get(event.flags) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(snaking) if state.snakings->Array.some(pending => pending.element == snaking.element) => {
      state: {...state, snakings: [snaking], snakingRound: Null.null, snakingStarted: true},
      diagnostic: InsufficientEvidence,
    }
  | Some(snaking) =>
    // Water is presented first regardless of packet arrival order.
    let snakings =
      snaking.element == Water
        ? [snaking]->Array.concat(state.snakings)
        : state.snakings->Array.concat([snaking])
    let opening =
      !state.snakingStarted && state.phase == One && Option.isSome(world.combatStart())
        ? Some(0)
        : None
    let round = advanceRound(
      state.snakingRound->Null.toOption->Option.orElse(opening),
      snaking,
      state.phase,
    )
    let next = {
      ...state,
      snakings: snakings->Array.length > 1 ? [] : snakings,
      snakingRound: round->Null.fromOption,
      snakingStarted: true,
    }
    switch (snakings->Array.get(0), snakings->Array.get(1)) {
    | (Some(first), Some(second)) =>
      let (key, values) = switch round {
      | Some(round) if round > openingRounds => (
          "snakingSwap",
          dict{
            "mechanic": Fight.mechanicKey(first.mechanic),
            "role": swapRole(round, first.mechanic),
          },
        )
      | _ => (
          Option.isNone(round) ? "snakingPairUnknown" : "snakingPair",
          dict{
            "firstElement": Fight.elementKey(first.element),
            "firstMechanic": Fight.mechanicKey(first.mechanic),
            "secondElement": Fight.elementKey(second.element),
            "secondMechanic": Fight.mechanicKey(second.mechanic),
          },
        )
      }
      {
        state: next,
        alerts: [authoredAlert(key, ~options={severity: Info, durationMs: 6000.0, values})],
      }
    | _ => {state: next}
    }
  }

let localTarget = ({event, world}: context) => world.player.matches(event.targetId)
let snakingDebuff_updateState = ({event, state}: context) => {
  ...state,
  snakingDebuff: Null.make(event.effectId == "136E" ? Fight.Fire : Fight.Water),
}
let snakingDebuff_postRun = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(event.effectId == "136E" ? "redTarget" : "blueTarget", ~options={severity: Info}),
  ],
}
let snakingDebuffCleanup_updateState = ({state}: context) => {...state, snakingDebuff: Null.null}
// The final-phase debuffs announce assignments. 136E and 136F control targeting filters.
let xtremeSnakingDebuff_postRun = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(event.effectId == "12DB" ? "redDebuff" : "blueDebuff", ~options={severity: Info}),
  ],
}
let deepVarial_postRun = ({event}: context): decision<state> => {
  let values = dict{
    "direction": event.location == "02" ? "N" : "S",
    "mechanic": event.flags == "00800040" ? "stack" : "spread",
  }
  {alerts: [authoredAlert("deepVarial", ~options={severity: Info, values})]}
}

let rules = [
  bindAbility({
    id: "snaking-opening-cast",
    eventKind: StartsUsing,
    match: {abilityId: One("B5D9"), source: "Red Hot"},
    condition: snakingOpeningCast_condition,
    updateState: snakingOpeningCast_updateState,
  }),
  bindAbility({
    id: "snaking-opening-action",
    eventKind: ActionEffect,
    match: {abilityId: One("B5D9"), source: "Red Hot"},
    condition: snakingOpeningAction_condition,
    updateState: snakingOpeningAction_updateState,
  }),
  bindMapEffect({
    id: "snaking-flags",
    eventKind: MapEffect,
    match: {
      location: Many(["16", "0F", "10", "15", "0E", "11", "14", "13", "12"]),
      flags: Many(["00020001", "00200010", "00800040", "02000100", "08000400", "20001000"]),
    },
    postRun: snakingFlags_postRun,
  }),
  onCast("firesnaking", {abilityId: Many(["B381", "B5AE"]), source: "Red Hot"}, bigAoe()),
  bindEffect({
    id: "snaking-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["136E", "136F"])},
    condition: localTarget,
    updateState: snakingDebuff_updateState,
    postRun: snakingDebuff_postRun,
  }),
  bindEffect({
    id: "snaking-debuff-cleanup",
    eventKind: LosesEffect,
    match: {effectId: Many(["136E", "136F"])},
    condition: localTarget,
    updateState: snakingDebuffCleanup_updateState,
  }),
  bindEffect({
    id: "xtreme-snaking-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(["12DB", "12DC"])},
    condition: localTarget,
    postRun: xtremeSnakingDebuff_postRun,
  }),
  bindMapEffect({
    id: "deep-varial",
    eventKind: MapEffect,
    match: {location: Many(["02", "04"]), flags: Many(["00800040", "08000400"])},
    postRun: deepVarial_postRun,
  }),
]

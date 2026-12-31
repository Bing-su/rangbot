open EncounterDefinition
module Fight = R10sState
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

let advanceRound = (state: state, snaking: Fight.snaking, world: Fight.world): Fight.progress => {
  let round = switch state.progress {
  | Unseen if state.phase == One && Option.isSome(world.combatStart()) => Some(0)
  | Opening => Some(0)
  | Tracking(n) => Some(n)
  | Unseen | Unknown => None
  }
  switch round {
  | None => Unknown
  // Firesnaking follows all four opening map rounds. Shorter histories are incomplete.
  | Some(n) if state.phase != One && n < openingRounds => Unknown
  // Later busters interrupt the swap order without advancing it.
  | Some(n) if snaking.element == Fire && (n < openingRounds || snaking.mechanic != Buster) =>
    Tracking(n + 1)
  | Some(n) => Tracking(n)
  }
}

let swapRole = (round, mechanic: Fight.mechanic) =>
  switch (mechanic, round - openingRounds) {
  | (Buster, _) => "tank"
  | (_, 1) => "healer"
  | (_, 2) => "melee"
  | _ => "ranged"
  }

let openingAttack: executionMatch = {abilityId: One("B5D9"), source: "Red Hot"}
let markOpening = ({state}: context) => {...state, progress: Fight.Opening}
let beforeFlags = ({state}: context) => state.phase == One && state.progress == Unseen

let warnPair = (progress: Fight.progress, water: Fight.mechanic, fire: Fight.mechanic) => {
  let (key, values) = switch progress {
  | Tracking(n) if n > openingRounds => (
      "snakingSwap",
      dict{"mechanic": Fight.mechanicKey(water), "role": swapRole(n, water)},
    )
  | _ => (
      progress == Unknown ? "snakingPairUnknown" : "snakingPair",
      dict{
        "firstElement": Fight.elementKey(Water),
        "firstMechanic": Fight.mechanicKey(water),
        "secondElement": Fight.elementKey(Fire),
        "secondMechanic": Fight.mechanicKey(fire),
      },
    )
  }
  authoredAlert(key, ~options={...info, durationMs: 6000.0, values})
}

let snakingFlags_postRun = ({event, state, world}: context): decision<state> =>
  switch snakingFlags->Map.get(event.flags) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(snake) =>
    let progress = advanceRound(state, snake, world)
    switch state.pendingSnake->Null.toOption {
    | None => {state: {...state, pendingSnake: Null.make(snake), progress}}
    | Some(previous) if previous.element == snake.element => {
        state: {...state, pendingSnake: Null.make(snake), progress: Unknown},
        diagnostic: InsufficientEvidence,
      }
    | Some(previous) =>
      let (water, fire) = snake.element == Water ? (snake, previous) : (previous, snake)
      {
        state: {...state, pendingSnake: Null.null, progress},
        alerts: [warnPair(progress, water.mechanic, fire.mechanic)],
      }
    }
  }

let localTarget = ({event, world}: context) => world.player.matches(event.targetId)
let elements = matchEffects([("136E", Fight.Fire), ("136F", Fight.Water)])
let gainElement = ({state, event}: context): decision<state> => {
  let element = elements.require(event.effectId)
  let key = element == Fight.Fire ? "redTarget" : "blueTarget"
  announce(key, ~options=info, ~state={...state, snakingDebuff: Null.make(element)})
}
let loseElement = ({state, event}: context) =>
  state.snakingDebuff->Null.toOption == Some(elements.require(event.effectId))
    ? {...state, snakingDebuff: Null.null}
    : state

// The final-phase debuffs announce assignments. 136E and 136F control targeting filters.
let xtremeSnakingDebuff_postRun = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.effectId == "12DB" ? "redDebuff" : "blueDebuff", ~options=info)],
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
    match: asCastMatch(openingAttack),
    condition: beforeFlags,
    updateState: markOpening,
  }),
  bindExecution({
    id: "snaking-opening-action",
    eventKind: ActionExecution,
    match: openingAttack,
    condition: beforeFlags,
    updateState: markOpening,
  }),
  bindMapEffect({
    id: "snaking-flags",
    eventKind: MapEffect,
    match: {
      location: Many(["16", "0F", "10", "15", "0E", "11", "14", "13", "12"]),
      flags: Many(snakingFlags->Map.keys->Array.fromIterator),
    },
    postRun: snakingFlags_postRun,
  }),
  onCast("firesnaking", {abilityId: Many(["B381", "B5AE"]), source: "Red Hot"}, bigAoe()),
  bindEffect({
    id: "snaking-debuff",
    eventKind: GainsEffect,
    match: {effectId: Many(elements.keys)},
    condition: localTarget,
    postRun: gainElement,
  }),
  bindEffect({
    id: "snaking-debuff-cleanup",
    eventKind: LosesEffect,
    match: {effectId: Many(elements.keys)},
    condition: localTarget,
    updateState: loseElement,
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

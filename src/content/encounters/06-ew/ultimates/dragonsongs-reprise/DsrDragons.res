open EncounterDefinition
open! DsrState
module Rules = DsrRules

let dragons = Many([nidhogg, hraesvelgr])
let greatWyrmsbreathBusters_postRun = ({event, world}: context) => {
  let nid = event.abilityId == "6D32"
  if world.player.isRole("tank") {
    Rules.alert(nid ? "nidhogg.tanksApart" : "hraesvelgr.tanksApart")
  } else {
    Rules.infoAlert(nid ? "nidhogg.nidTankbuster" : "hraesvelgr.hraesvelgrTankbuster")
  }
}
let greatWyrmsbreathGlowCollect_condition = ({state, event}: context) =>
  !(state.glows->Array.includes(event.abilityId))
let greatWyrmsbreathGlowCollect_updateState = ({state, event}: context) => {
  ...state,
  glows: state.glows->Array.concat([event.abilityId]),
}
let greatWyrmsbreathShared_guard = ({state}: context) => state.phase == Dragons
let greatWyrmsbreathShared_postRun = ({state, world}: context): Rules.decision => {
  let alerts = if state.glows->Array.length == 2 {
    [
      authoredAlert(
        "bothBreaths.sharedBuster",
        ~options={severity: world.player.isRole("tank") ? Alert : Info},
      ),
    ]
  } else {
    []
  }
  {state: {...state, glows: []}, alerts}
}
let mortalVowHolder_updateState = ({state, event}: context) => {
  ...state,
  vow: Null.make(playerTarget(event)),
}
let nidhoggActor_condition = ({event}: context) =>
  event.npcNameId == "3458" && event.npcBaseId == "12612"
let nidhoggActor_updateState = ({state, event, world}: context) => {
  ...state,
  dragon: world.actor(Some(event.id)).reference,
}

type wingCapture = {dragon: actorReference, sampleFromMs: float}
let hallowedWings_updateState = ({state}: captured<wingCapture>) => {
  ...state,
  wings: state.wings + 1,
}
let hallowedWings_capture = ({state, nowMs}: captured<wingCapture>): wingCapture => {
  dragon: state.wings == 1 ? state.dragon : Null.null,
  sampleFromMs: nowMs,
}
let hallowedWings_request = ({capture}: captured<wingCapture>) =>
  requestPosition(capture.dragon, capture.sampleFromMs)
let hallowedWings_guard = ({state}: captured<wingCapture>) => state.phase == Dragons
let hallowedWings_postRun = ({event, world, capture, query}: captured<wingCapture>) => {
  let left = event.abilityId == "6D23" || event.abilityId == "6D24"
  let headDown = event.abilityId == "6D23" || event.abilityId == "6D26"
  let tank = world.player.isRole("tank")
  let head = switch (headDown, tank) {
  | (true, true) => "tanksNear"
  | (true, false) => "partyFar"
  | (false, true) => "tanksFar"
  | (false, false) => "partyNear"
  }
  let wings = left ? "left" : "right"
  let values = dict{"wings": wings, "head": head}
  let sample = position(world, capture.dragon, capture.sampleFromMs, query)
  let (key, values) = switch sample {
  | Some(sample) if sample.x != 100.0 =>
    let dive = sample.x < 100.0 ? "forward" : "backward"
    ("wings.wingsDiveHead", Input.collect(values, "dive", dive))
  | _ => ("wings.wingsHead", values)
  }
  Rules.alerts([authoredAlert(key, ~options={durationMs: 6000.0, values})])
}
type breathReminder = EffectReminder.context<state>
let breathStillActive = ({state} as context: breathReminder) =>
  state.phase != DragonKing && EffectReminder.isActive(context)
let warnBreath = ({event}: breathReminder) =>
  Rules.infoAlert(event.effectId == "B52" ? "wyrmsbreath.hraesvelgr" : "wyrmsbreath.nidhogg")

let flameAssignments_condition = ({state}: context) => !state.flameCalled
let flameAssignments_postRun = ({state, event, world}: context): Rules.decision => {
  let collect = (effectId, targets) =>
    event.effectId == effectId && !(targets->Array.includes(event.targetId))
      ? targets->Array.concat([event.targetId])
      : targets
  let spreads = collect("AC6", state.spreads)
  let stacks = collect("AC7", state.stacks)
  let flameCalled = spreads->Array.length >= 4 && stacks->Array.length >= 2
  let next = {...state, spreads, stacks, flameCalled}
  if !flameCalled {
    {state: next}
  } else {
    let key = if spreads->Array.some(world.player.matches) {
      "flame.spread"
    } else if stacks->Array.some(world.player.matches) {
      "flame.stack"
    } else {
      "flame.nodebuff"
    }
    {state: next, alerts: [authoredAlert(key, ~options=Rules.info)]}
  }
}

let rules = [
  bindAbilitySources({
    id: "great-wyrmsbreath-busters",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6D32", "6D34"]), sources: dragons},
    postRun: greatWyrmsbreathBusters_postRun,
  }),
  bindAbilitySources({
    id: "great-wyrmsbreath-glow-collect",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6D33", "6D35"]), sources: dragons},
    condition: greatWyrmsbreathGlowCollect_condition,
    updateState: greatWyrmsbreathGlowCollect_updateState,
  }),
  bindAbilitySources({
    id: "great-wyrmsbreath-shared",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6D33", "6D35"]), sources: dragons},
    delayMs: Fixed(300.0),
    suppressMs: Fixed(1000.0),
    guard: greatWyrmsbreathShared_guard,
    postRun: greatWyrmsbreathShared_postRun,
  }),
  bindEffect({
    id: "mortal-vow-holder",
    eventKind: GainsEffect,
    match: {effectId: One("B50")},
    suppressMs: Fixed(1000.0),
    updateState: mortalVowHolder_updateState,
  }),
  bindAbilitySources({
    id: "akh-afah",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6D41", "6D43"]), sources: dragons},
    suppressMs: Fixed(2000.0),
    alert: authoredAlert("akhAfah.groups"),
  }),
  bindCombatantObserver({
    id: "nidhogg-actor",
    eventKind: AddedCombatant,
    condition: nidhoggActor_condition,
    updateState: nidhoggActor_updateState,
  }),
  bindPositionCast({
    id: "hallowed-wings",
    eventKind: StartsUsing,
    match: {abilityId: Many(["6D23", "6D24", "6D26", "6D27"]), source: hraesvelgr},
    updateState: hallowedWings_updateState,
    capture: hallowedWings_capture,
    request: hallowedWings_request,
    guard: hallowedWings_guard,
    postRun: hallowedWings_postRun,
  }),
  onCast("hot-wing", {abilityId: One("6D2B"), source: nidhogg}, callout("hotWing.text")),
  onCast("hot-tail", {abilityId: One("6D2D"), source: nidhogg}, callout("hotTail.text")),
  bindEffect({
    id: "boiling-freezing",
    eventKind: GainsEffect,
    match: {effectId: Many(["B52", "B53"])},
    condition: EffectReminder.isTarget,
    delayMs: EffectReminder.beforeExpiry(6000.0),
    task: {policy: ReplacePending},
    guard: breathStillActive,
    postRun: warnBreath,
  }),
  bindEffect({
    id: "pyretic",
    eventKind: GainsEffect,
    match: {effectId: One("B52")},
    condition: EffectReminder.isTarget,
    delayMs: EffectReminder.beforeExpiry(1000.0),
    task: {policy: ReplacePending},
    guard: breathStillActive,
    alert: authoredAlert("pyretic.text", ~options={severity: Info, durationMs: 4000.0}),
  }),
  bindEffect({
    id: "flame-assignments",
    eventKind: GainsEffect,
    match: {effectId: Many(["AC6", "AC7"])},
    condition: flameAssignments_condition,
    postRun: flameAssignments_postRun,
  }),
]

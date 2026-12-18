open EncounterDefinition
module Fight = R2sState
type state = Fight.state
type context = Fight.context
type venomContext = EffectReminder.context<state>
type recipient = EffectReminder.recipient

let poisonMessage = (state: state, exploding) =>
  switch state.poison->Null.toOption {
  | None => "defamations"
  | Some(poison) => poison == exploding ? "defamationOnYou" : "avoidDefamations"
  }

let poisonGroup = (event: Fight.event) => event.durationMs > 30000.0 ? "long" : "short"
let newPoison = (context: context) =>
  Fight.personal(context) && context.state.poison->Null.toOption != Some(poisonGroup(context.event))

let rememberPoison = ({event, state}: context) => {
  ...state,
  poison: Null.make(poisonGroup(event)),
}
let warnPoison = exploding =>
  ({state}: context): decision<state> => {
    alerts: [authoredAlert(poisonMessage(state, exploding), ~options={durationMs: 6000.0})],
  }

// Towers follow the opposite duration group's explosion.
let towerDelay = ({event}: context) => poisonGroup(event) == "long" ? 26000.0 : 46000.0

let knownDuration = duration => [12000.0, 28000.0, 44000.0, 62000.0]->Array.includes(duration)

let rememberVenom = ({event, state}: venomContext): decision<state> => {
  // Each player has one assignment, and each duration has one Alpha and one Beta.
  let remaining =
    state.venom->Array.filter(member =>
      member.effect.targetId != event.targetId &&
        !(member.effect.effectId == event.effectId && member.durationMs == event.durationMs)
    )
  if knownDuration(event.durationMs) {
    {state: {...state, venom: remaining->Array.concat([EffectReminder.recipient(event)])}}
  } else {
    {state: {...state, venom: remaining}, diagnostic: InsufficientEvidence}
  }
}

let memberAt = (context: venomContext, effectId) =>
  context.state.venom->Array.find(member =>
    member.effect.effectId == effectId && member.durationMs == context.event.durationMs
  )

let activeName = (world, member: option<recipient>) =>
  switch member {
  | Some(member) if member.name != "" && EffectReminder.hasActiveEffect(world, member.effect) =>
    member.name
  | _ => "???"
  }

let currentAssignment = (context: venomContext) => {
  let event = context.event
  switch memberAt(context, event.effectId) {
  | Some(member) =>
    member.effect.targetId == event.targetId &&
    member.effect.sourceId == event.sourceId &&
    EffectReminder.isActive(context)
  | None => false
  }
}

let personalAssignment = (context: venomContext) =>
  if knownDuration(context.event.durationMs) {
    currentAssignment(context)
  } else {
    // The player still needs a warning even if the partner cannot be inferred.
    EffectReminder.isActive(context)
  }

let warnPlayer = (context: venomContext): decision<state> => {
  let partnerEffect = context.event.effectId == "F5C" ? "F5D" : "F5C"
  let player = activeName(context.world, memberAt(context, partnerEffect))
  {alerts: [authoredAlert("mergePlayer", ~options={values: dict{"player": player}})]}
}

let warnOthers = (context: venomContext): decision<state> => {
  let beta = memberAt(context, "F5D")
  let betaId = beta->Option.map(member => member.effect.targetId)
  if context.world.player.matches(betaId) {
    {}
  } else {
    let alpha = activeName(context.world, memberAt(context, "F5C"))
    let beta = activeName(context.world, beta)
    {
      alerts: [
        authoredAlert(
          "mergeOthers",
          ~options={severity: Info, values: dict{"alpha": alpha, "beta": beta}},
        ),
      ],
    }
  }
}

// All eight gains belong to one wave. Keep both explosion times anchored to the first gain.
let poisonWaveMs = 46000.0
let rules = [
  bindEffect({
    id: "poison-towers",
    eventKind: GainsEffect,
    match: {effectId: One("F5E")},
    condition: newPoison,
    updateState: rememberPoison,
    delayMs: Computed(towerDelay),
    task: {policy: ReplacePending},
    alert: authoredAlert("global.getTowers"),
  }),
  bindEffect({
    id: "poison-first",
    eventKind: GainsEffect,
    match: {effectId: One("F5E")},
    delayMs: Fixed(20000.0),
    suppressMs: Fixed(poisonWaveMs),
    postRun: warnPoison("short"),
  }),
  bindEffect({
    id: "poison-second",
    eventKind: GainsEffect,
    match: {effectId: One("F5E")},
    delayMs: Fixed(40000.0),
    suppressMs: Fixed(poisonWaveMs),
    postRun: warnPoison("long"),
  }),
  bindEffect({
    id: "beeloved-collect",
    eventKind: GainsEffect,
    match: {effectId: Many(["F5C", "F5D"])},
    postRun: rememberVenom,
  }),
  bindEffect({
    id: "beeloved-player",
    eventKind: GainsEffect,
    match: {effectId: Many(["F5C", "F5D"])},
    condition: EffectReminder.isTarget,
    delayMs: EffectReminder.beforeExpiry(10000.0),
    task: EffectReminder.replaceOnRefresh(),
    guard: personalAssignment,
    postRun: warnPlayer,
  }),
  bindEffect({
    id: "beeloved-others",
    eventKind: GainsEffect,
    match: {effectId: One("F5C")},
    condition: context => !EffectReminder.isTarget(context),
    delayMs: EffectReminder.beforeExpiry(10000.0),
    task: EffectReminder.replaceOnRefresh(),
    guard: currentAssignment,
    postRun: warnOthers,
  }),
]

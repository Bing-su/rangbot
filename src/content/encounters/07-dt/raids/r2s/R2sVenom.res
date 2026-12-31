open EncounterDefinition
module Fight = R2sState
type state = Fight.state
module Machine = Mechanic.Timed
type group = Short | Long
type poison = {group: Null.t<group>}
type message = WaveStarted | Assigned(group) | Explosion(group) | Towers
type venomContext = EffectReminder.context<state>
type recipient = EffectReminder.recipient

let poison: effectMatch = {effectId: One("F5E")}
let alphaId = "F5C"
let betaId = "F5D"
let beeloved: effectMatch = {effectId: Many([alphaId, betaId])}
let mergeWarning = EffectReminder.beforeExpiry(10000.0)

let poisonMessage = (local: poison, exploding) =>
  switch local.group->Null.toOption {
  | None => "defamations"
  | Some(poison) => poison == exploding ? "defamationOnYou" : "avoidDefamations"
  }

let react = (state: poison, message, _): Machine.decision<poison, message> =>
  switch message {
  | WaveStarted => {timers: [After(20000.0, Explosion(Short)), After(40000.0, Explosion(Long))]}
  | Assigned(group) if state.group->Null.toOption == Some(group) => {}
  | Assigned(group) =>
    // Only a personal correction moves the tower, after the opposite group's explosion.
    let delay = group == Long ? 26000.0 : 46000.0
    {localState: {group: Null.make(group)}, timers: [Replace(delay, Towers)]}
  | Explosion(group) => {
      alerts: [authoredAlert(poisonMessage(state, group), ~options={durationMs: 6000.0})],
    }
  | Towers => {alerts: [authoredAlert("global.getTowers")]}
  }

let poisonWave = Machine.make(
  ~id="poison",
  ~initial=() => {group: Null.null},
  ~react,
  [
    Machine.gain(poison, "poison-towers", (_, event, world) =>
      world.player.matches(event.targetId)
        ? Now(Assigned(event.durationMs > 30000.0 ? Long : Short))
        : Ignore
    ),
    Machine.gain(poison, "poison-wave", ~suppressMs=46000.0, (_, _, _) => Now(WaveStarted)),
  ],
)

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
  let partnerEffect = context.event.effectId == alphaId ? betaId : alphaId
  let player = activeName(context.world, memberAt(context, partnerEffect))
  {alerts: [authoredAlert("mergePlayer", ~options={values: dict{"player": player}})]}
}

let warnOthers = (context: venomContext): decision<state> => {
  let beta = memberAt(context, betaId)
  let betaPlayerId = beta->Option.map(member => member.effect.targetId)
  if context.world.player.matchesOptional(betaPlayerId) {
    {}
  } else {
    let alpha = activeName(context.world, memberAt(context, alphaId))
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

let rules = [
  poisonWave,
  bindEffect({
    id: "beeloved-collect",
    eventKind: GainsEffect,
    match: beeloved,
    postRun: rememberVenom,
  }),
  bindEffect({
    id: "beeloved-player",
    eventKind: GainsEffect,
    match: beeloved,
    condition: EffectReminder.isTarget,
    delayMs: mergeWarning,
    task: EffectReminder.replaceOnRefresh(),
    guard: personalAssignment,
    postRun: warnPlayer,
  }),
  bindEffect({
    id: "beeloved-others",
    eventKind: GainsEffect,
    match: {effectId: One(alphaId)},
    condition: context => !EffectReminder.isTarget(context),
    delayMs: mergeWarning,
    task: EffectReminder.replaceOnRefresh(),
    guard: currentAssignment,
    postRun: warnOthers,
  }),
]

open EncounterDefinition

type gazeTarget = EffectReminder.recipient
type state = {gazeTargets: array<gazeTarget>, seenFirstCastellation: bool, floating: bool}
type stateContext = {state: state}
type player = {matches: option<string> => bool}
type world = {player: player}
type gazeContext = EffectReminder.context<state>
type mark = {data0?: string}
type markContext = {event: mark, world: world}
type levitationContext = {state: state, event: targetEvent, world: targetWorld}

let boss = "Queen Eternal"
let cast = castFrom(boss)
let info = {severity: Info}
let initialState = () => {gazeTargets: [], seenFirstCastellation: false, floating: false}

let forceWarnings =
  [
    ("8F1E", "global.goRight"),
    ("8F1F", "global.rightThenLeft"),
    ("8F20", "global.goLeft"),
    ("8F21", "global.leftThenRight"),
  ]->Array.map(((abilityId, key)) =>
    cast("legitimate-force-" ++ abilityId->String.toLowerCase, One(abilityId), callout(key))
  )

let coneWarnings = [
  ("04000100", "global.goRight"),
  ("08000100", "frontCorner"),
  ("10000100", "global.goLeft"),
]->Array.map(((flags, key)) =>
  bindMapEffect({
    id: "aethertithe-" ++ flags,
    eventKind: MapEffect,
    match: {flags: One(flags)},
    alert: authoredAlert(key),
  })
)

let gravity = (id, floating, message) =>
  bindSystemLog({
    id: "gravity-" ++ id,
    eventKind: SystemLogMessage,
    match: {id: One(id)},
    postRun: ({state}: stateContext) => {
      state: {...state, floating},
      alerts: state.seenFirstCastellation ? [authoredAlert(message, ~options=info)] : [],
    },
  })

let collectGaze = ({state, event, world}: gazeContext): decision<state> => {
  let target = EffectReminder.recipient(event)
  let samePlayer = (previous: gazeTarget) => previous.effect.targetId == event.targetId
  if state.gazeTargets->Array.some(samePlayer) {
    let gazeTargets =
      state.gazeTargets->Array.map(previous => samePlayer(previous) ? target : previous)
    {state: {...state, gazeTargets}}
  } else {
    let next = {...state, gazeTargets: state.gazeTargets->Array.concat([target])}
    {
      state: next,
      alerts: world.player.matches(Some(event.targetId))
        ? [authoredAlert("gazeLater", ~options=info)]
        : [],
    }
  }
}

let gazeAlert = (targets: array<gazeTarget>, world: targetWorld) => {
  let isLocal = ({effect}: gazeTarget) => world.player.matches(Some(effect.targetId))
  let personal = targets->Array.some(isLocal)
  let others =
    targets
    ->Array.filter(target => target.name != "" && !isLocal(target))
    ->Array.map(target => target.name)
  let alarm = {severity: Alarm}
  switch others->Array.get(0) {
  | None => authoredAlert("lookAway", ~options=alarm)
  | Some(first) =>
    let target = personal ? first : others->Array.join(", ")
    let key = personal ? "gazeOnYou" : "gazeFromOthers"
    authoredAlert(key, ~options={...alarm, values: dict{"target": target}})
  }
}

let announceGaze = ({state, world}: EffectReminder.context<state>): decision<state> => {
  let active =
    state.gazeTargets->Array.filter(target => EffectReminder.hasActiveEffect(world, target.effect))
  {
    state: {...state, gazeTargets: []},
    alerts: active->Array.length == 0 ? [] : [gazeAlert(active, world)],
  }
}

let encounter = define({
  id: "dt-trial-queen-eternal",
  zoneId: Zone("4B2"),
  initialState,
  triggers: [
    ...forceWarnings,
    cast("raidwide", Many(["8EFE", "8EFF", "8F00", "9A6B"]), aoe()),
    cast(
      "aethertithe-raidwide",
      One("8EFC"),
      callout("lightRepeatedAoe", ~options={...info, durationMs: 30000.0}),
    ),
    ...coneWarnings,
    onHeadMarker("prosecution-of-war", One("00DA"), tankBuster()),
    onHeadMarker("ruthless-regalia", One("0001"), callout("regaliaOnYou"), ~condition=isTarget),
    cast("knockback", Many(["8F01", "8F03"]), knockback()),
    bindEffect({
      id: "initial-levitation",
      eventKind: GainsEffect,
      match: {effectId: One("EE6")},
      condition: ({state, event, world}: levitationContext) =>
        !state.seenFirstCastellation && isTarget({event, world}),
      updateState: ({state}: levitationContext) => {...state, floating: true},
      alert: authoredAlert("floating", ~options=info),
    }),
    gravity("2940", false, "falling"),
    gravity("2941", true, "floating"),
    bindAbility({
      id: "castellation",
      eventKind: ActionEffect,
      match: {abilityId: One("8F05")},
      postRun: ({state}: stateContext) => {
        let key = state.floating ? "middleWindows" : "groundWindows"
        {state: {...state, seenFirstCastellation: true}, alerts: [authoredAlert(key)]}
      },
    }),
    cast("brutal-crown", One("8F19"), callout("robotCircle")),
    bindMarker({
      id: "divide-and-conquer",
      eventKind: HeadMarker,
      match: {markerId: One("0209")},
      // This marker is aimed at the boss; its data word carries the player's ID.
      condition: ({world, event}: markContext) => world.player.matches(event.data0),
      response: spread(),
    }),
    bindEffect({
      id: "authority-gaze-targets",
      eventKind: GainsEffect,
      match: {effectId: One("EE7")},
      postRun: collectGaze,
    }),
    bindEffect({
      id: "authority-gaze-look-away",
      eventKind: GainsEffect,
      match: {effectId: One("EE7")},
      delayMs: EffectReminder.beforeExpiry(5000.0),
      suppressMs: Fixed(5000.0),
      postRun: announceGaze,
    }),
    onGainsEffect(
      "authority-hold-preview",
      {effectId: One("1022")},
      callout("bombSoon", ~options=info),
      ~condition=isTarget,
    ),
    EffectReminder.personal(
      "authority-hold-stop",
      {effectId: One("1022")},
      callout("stopEverything", ~options={severity: Alarm}),
      ~leadMs=4000.0,
    ),
    onHeadMarker("authority-flare", One("0147"), callout("flareOnYou"), ~condition=isTarget),
    onHeadMarker(
      "authority-dorito",
      One("0037"),
      callout("global.doritoStack"),
      ~condition=isTarget,
    ),
    cast("dynastic-diadem", One("9C7A"), callout("global.getUnder", ~options=info)),
    cast(
      "royal-banishment",
      One("8F24"),
      callout("fiveAoes", ~options={...info, durationMs: 30000.0}),
    ),
  ],
})

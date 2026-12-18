open EncounterDefinition

type gazeTarget = {id: string, name: string}
type state = {gazeTargets: array<gazeTarget>, seenFirstCastellation: bool, floating: bool}
type stateContext = {state: state}
type player = {matches: option<string> => bool}
type world = {player: player}
type gaze = {targetId: string, target: string, durationMs: float}
type gazeContext = {state: state, event: gaze, world: world}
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

let collectGaze = ({state, event, world}: gazeContext): decision<state> =>
  if state.gazeTargets->Array.some(target => target.id == event.targetId) {
    {}
  } else {
    let target = {id: event.targetId, name: event.target}
    let next = {...state, gazeTargets: state.gazeTargets->Array.concat([target])}
    {
      state: next,
      alerts: world.player.matches(Some(event.targetId))
        ? [authoredAlert("gazeLater", ~options=info)]
        : [],
    }
  }

let announceGaze = ({state, world}: gazeContext): decision<state> => {
  let isLocal = ({id}: gazeTarget) => world.player.matches(Some(id))
  let personal = state.gazeTargets->Array.some(isLocal)
  let others =
    state.gazeTargets
    ->Array.filter(target => target.name != "" && !isLocal(target))
    ->Array.map(target => target.name)
  let alarm = {severity: Alarm}
  let alert = switch others->Array.get(0) {
  | None => authoredAlert("lookAway", ~options=alarm)
  | Some(first) =>
    let target = personal ? first : others->Array.join(", ")
    let key = personal ? "gazeOnYou" : "gazeFromOthers"
    authoredAlert(key, ~options={...alarm, values: dict{"target": target}})
  }
  {state: {...state, gazeTargets: []}, alerts: [alert]}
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
    bindMarker({
      id: "prosecution-of-war",
      eventKind: HeadMarker,
      match: {markerId: One("00DA")},
      response: tankBuster({}),
    }),
    bindMarker({
      id: "ruthless-regalia",
      eventKind: HeadMarker,
      match: {markerId: One("0001")},
      condition: isTarget,
      alert: authoredAlert("regaliaOnYou"),
    }),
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
      delayMs: Computed(
        ({event}: gazeContext) => ReactionTiming.remaining(event.durationMs, 5000.0),
      ),
      suppressMs: Fixed(5000.0),
      postRun: announceGaze,
    }),
    bindEffect({
      id: "authority-hold-preview",
      eventKind: GainsEffect,
      match: {effectId: One("1022")},
      condition: isTarget,
      alert: authoredAlert("bombSoon", ~options=info),
    }),
    bindEffect({
      id: "authority-hold-stop",
      eventKind: GainsEffect,
      match: {effectId: One("1022")},
      condition: isEffectTarget,
      delayMs: Computed(effectLeadTime(4000.0, _)),
      alert: authoredAlert("stopEverything", ~options={severity: Alarm}),
    }),
    bindMarker({
      id: "authority-flare",
      eventKind: HeadMarker,
      match: {markerId: One("0147")},
      condition: isTarget,
      alert: authoredAlert("flareOnYou"),
    }),
    bindMarker({
      id: "authority-dorito",
      eventKind: HeadMarker,
      match: {markerId: One("0037")},
      condition: isTarget,
      alert: authoredAlert("global.doritoStack"),
    }),
    cast("dynastic-diadem", One("9C7A"), callout("global.getUnder", ~options=info)),
    cast(
      "royal-banishment",
      One("8F24"),
      callout("fiveAoes", ~options={...info, durationMs: 30000.0}),
    ),
  ],
})

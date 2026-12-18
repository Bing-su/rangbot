open EncounterDefinition
module Data = JeunoState

let boss = "Shadow Lord"
let shadow = "Lordly Shadow"
let cast = castFrom(boss)

type fireKeys = {alone: string, battlements: string, keep: string}
let fire = (id, abilityId, keys) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {source: boss, abilityId: One(abilityId)},
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(200.0),
    postRun: ({state}: Data.stateContext) => {
      let key = if state.burningBattlements {
        keys.battlements
      } else if state.burningKeep {
        keys.keep
      } else {
        keys.alone
      }
      {
        state: {...state, burningBattlements: false, burningKeep: false},
        alerts: [authoredAlert(key, ~options=Data.infoFor(6000.0))],
      }
    },
  })

let darkNebula = ({state}: Data.stateContext): decision<Data.state> => {
  let key = state.pastFirstNebula
    ? "shadow-lord-dark-nebula.lineMultiKnockback"
    : "shadow-lord-dark-nebula.lineSingleKnockback"
  {
    state: {...state, pastFirstNebula: true},
    alerts: [authoredAlert(key, ~options=Data.alertFor(3000.0))],
  }
}

let announceCast = (messages: matchTable<string>, durationMs, {event}: Data.castContext): decision<
  Data.state,
> =>
  switch messages.get(event.abilityId) {
  | None => {diagnostic: InsufficientEvidence}
  | Some(key) => {alerts: [authoredAlert(key, ~options={durationMs: durationMs})]}
  }

let mappedCast = (id, source, messages: matchTable<string>, durationMs) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {source, abilityId: Many(messages.keys)},
    postRun: announceCast(messages, durationMs, _),
  })

let shadowImplosion = matchAbility([
  ("9F44", "lordly-shadow-implosion.rightAndOut"),
  ("9F45", "lordly-shadow-implosion.leftAndOut"),
])

let rules = [
  mappedCast(
    "shadow-lord-giga-slash",
    boss,
    matchAbility([
      ("9F3E", "shadow-lord-giga-slash.rightThenLeft"),
      ("9F3F", "shadow-lord-giga-slash.leftThenRight"),
    ]),
    10000.0,
  ),
  mappedCast(
    "lordly-shadow-giga-slash",
    shadow,
    matchAbility([
      ("9F3E", "lordly-shadow-giga-slash.rightThenLeftShadow"),
      ("9F3F", "lordly-shadow-giga-slash.leftThenRightShadow"),
    ]),
    10000.0,
  ),
  cast(
    "shadow-lord-umbra-smash",
    One("9F5B"),
    callout("shadow-lord-umbra-smash.avoidRadiatingLines", ~options=Data.infoFor(5000.0)),
  ),
  cast("shadow-lord-flames-of-hatred", One("9F69"), aoe(~options={durationMs: 3000.0}, ())),
  cast("shadow-lord-cthonic-fury", Many(["9F4A", "9F4B"]), aoe(~options={durationMs: 6000.0}, ())),
  bindAbility({
    id: "shadow-lord-burning-battlements",
    eventKind: StartsUsing,
    match: {source: boss, abilityId: One("9F4F")},
    updateState: ({state}: Data.stateContext) => {...state, burningBattlements: true},
  }),
  bindAbility({
    id: "shadow-lord-burning-keep",
    eventKind: StartsUsing,
    match: {source: boss, abilityId: One("9F4E")},
    updateState: ({state}: Data.stateContext) => {...state, burningKeep: true},
  }),
  fire(
    "shadow-lord-burning-moat",
    "9F4D",
    {
      alone: "shadow-lord-burning-moat.getInCircles",
      battlements: "shadow-lord-burning-moat.moatWithBattlements",
      keep: "shadow-lord-burning-moat.moatWithKeep",
    },
  ),
  fire(
    "shadow-lord-burning-court",
    "9F4C",
    {
      alone: "shadow-lord-burning-court.outOfCircles",
      battlements: "shadow-lord-burning-court.courtWithBattlements",
      keep: "shadow-lord-burning-court.courtWithKeep",
    },
  ),
  mappedCast(
    "shadow-lord-implosion",
    boss,
    matchAbility([
      ("9F44", "shadow-lord-implosion.rightAndOut"),
      ("9F45", "shadow-lord-implosion.leftAndOut"),
    ]),
    7000.0,
  ),
  bindAbility({
    id: "lordly-shadow-implosion",
    eventKind: StartsUsing,
    match: {source: shadow, abilityId: Many(shadowImplosion.keys)},
    delayMs: Fixed(3000.0),
    postRun: announceCast(shadowImplosion, 7000.0, _),
  }),
  bindAbility({
    id: "shadow-lord-nebula-progress",
    eventKind: ActionEffect,
    // Both knockback actions and the later milestones follow the first Nebula cast.
    match: {source: boss, abilityId: Many(["A23C", "9F51", "A0B9", "A177"])},
    updateState: ({state}: Data.stateContext) =>
      state.pastFirstNebula ? state : {...state, pastFirstNebula: true},
  }),
  bindAbility({
    id: "shadow-lord-dark-nebula",
    eventKind: StartsUsing,
    match: {source: boss, abilityId: One("9F50")},
    postRun: darkNebula,
  }),
  bindMarker({
    id: "shadow-lord-echoes-of-agony",
    eventKind: HeadMarker,
    match: {markerId: One("0221")},
    response: stack(~options={durationMs: 3000.0}, ()),
  }),
  bindSystemLog({
    id: "shadow-lord-tera-slash",
    eventKind: SystemLogMessage,
    match: {id: One("29AB")},
    response: bigAoe(~options=Data.alarmFor(10000.0), ()),
  }),
  bindMarker({
    id: "shadow-lord-unbridled-rage-collect",
    eventKind: HeadMarker,
    match: {markerId: One("01D7")},
    updateState: ({state, event}: Data.targetMarkerContext) => {
      ...state,
      rageTargets: state.rageTargets->Array.concat([event.targetId]),
    },
  }),
  bindAbility({
    id: "shadow-lord-unbridled-rage-call",
    eventKind: StartsUsing,
    match: {source: boss, abilityId: One("9F67")},
    delayMs: Fixed(500.0),
    postRun: ({state, world}: Data.playerContext) => {
      state: {...state, rageTargets: []},
      alerts: [
        Data.cleaveWarning(
          world,
          state.rageTargets,
          "shadow-lord-unbridled-rage-call.avoidCleave",
          3000.0,
        ),
      ],
    },
  }),
  bindMarker({
    id: "shadow-lord-dark-nova",
    eventKind: HeadMarker,
    match: {markerId: One("0137")},
    condition: isTarget,
    response: spread(~options={durationMs: 3000.0}, ()),
  }),
  onCast(
    "shadow-lord-binding-sigil",
    {abilityId: One("9F55")},
    callout("shadow-lord-binding-sigil.sigilDodge", ~options=Data.infoFor(10000.0)),
  ),
  onCast(
    "shadow-lord-damning-strikes",
    {abilityId: One("9F57")},
    callout("global.getTowers", ~options=Data.infoFor(7000.0)),
  ),
  mappedCast(
    "shadow-lord-nightfall-slash",
    boss,
    matchAbility([
      ("A424", "shadow-lord-nightfall-slash.rightLeftBack"),
      ("A425", "shadow-lord-nightfall-slash.rightLeftFront"),
      ("A426", "shadow-lord-nightfall-slash.leftRightBack"),
      ("A427", "shadow-lord-nightfall-slash.leftRightFront"),
    ]),
    10000.0,
  ),
  bindAbility({
    id: "lordly-shadow-umbra-smash",
    eventKind: StartsUsing,
    match: {abilityId: One("9F53")},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("lordly-shadow-umbra-smash.smashDodge", ~options=Data.infoFor(3000.0)),
  }),
  cast(
    "shadow-lord-doom-arc",
    One("9F66"),
    callout("common.bleedAoe", ~options=Data.infoFor(14000.0)),
  ),
]

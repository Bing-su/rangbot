open EncounterDefinition
module Data = JeunoState

let boss = enemy("Shadow Lord")
let shadow = enemy("Lordly Shadow")

type fireKeys = {alone: string, battlements: string, keep: string}
let fire = (id, abilityId, keys) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {source: boss.name, abilityId: One(abilityId)},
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

let warnFor = durationMs => (_, key) => announce(key, ~options={durationMs: durationMs})

let rules = [
  boss.mappedCast(
    "shadow-lord-giga-slash",
    [
      ("9F3E", "shadow-lord-giga-slash.rightThenLeft"),
      ("9F3F", "shadow-lord-giga-slash.leftThenRight"),
    ],
    Decide(warnFor(10000.0)),
  ),
  shadow.mappedCast(
    "lordly-shadow-giga-slash",
    [
      ("9F3E", "lordly-shadow-giga-slash.rightThenLeftShadow"),
      ("9F3F", "lordly-shadow-giga-slash.leftThenRightShadow"),
    ],
    Decide(warnFor(10000.0)),
  ),
  boss.cast(
    "shadow-lord-umbra-smash",
    ["9F5B"],
    callout("shadow-lord-umbra-smash.avoidRadiatingLines", ~options=Data.infoFor(5000.0)),
  ),
  boss.cast("shadow-lord-flames-of-hatred", ["9F69"], aoe(~options={durationMs: 3000.0}, ())),
  boss.cast("shadow-lord-cthonic-fury", ["9F4A", "9F4B"], aoe(~options={durationMs: 6000.0}, ())),
  bindAbility({
    id: "shadow-lord-burning-battlements",
    eventKind: StartsUsing,
    match: {source: boss.name, abilityId: One("9F4F")},
    updateState: ({state}: Data.stateContext) => {...state, burningBattlements: true},
  }),
  bindAbility({
    id: "shadow-lord-burning-keep",
    eventKind: StartsUsing,
    match: {source: boss.name, abilityId: One("9F4E")},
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
  boss.mappedCast(
    "shadow-lord-implosion",
    [("9F44", "shadow-lord-implosion.rightAndOut"), ("9F45", "shadow-lord-implosion.leftAndOut")],
    Decide(warnFor(7000.0)),
  ),
  shadow.mappedCast(
    "lordly-shadow-implosion",
    [
      ("9F44", "lordly-shadow-implosion.rightAndOut"),
      ("9F45", "lordly-shadow-implosion.leftAndOut"),
    ],
    DecideAfter(_ => 3000.0, warnFor(7000.0)),
  ),
  bindExecution({
    id: "shadow-lord-nebula-progress",
    eventKind: ActionExecution,
    // Both knockback actions and the later milestones follow the first Nebula cast.
    match: {source: boss.name, abilityId: Many(["A23C", "9F51", "A0B9", "A177"])},
    updateState: ({state}: Data.stateContext) =>
      state.pastFirstNebula ? state : {...state, pastFirstNebula: true},
  }),
  bindAbility({
    id: "shadow-lord-dark-nebula",
    eventKind: StartsUsing,
    match: {source: boss.name, abilityId: One("9F50")},
    postRun: darkNebula,
  }),
  onHeadMarker(
    "shadow-lord-echoes-of-agony",
    One("0221"),
    stack(~options={durationMs: 3000.0}, ()),
  ),
  bindSystemLog({
    id: "shadow-lord-tera-slash",
    eventKind: SystemLogMessage,
    match: {id: One("29AB")},
    response: bigAoe(~options=Data.alarmFor(10000.0), ()),
  }),
  onHeadMarker(
    "shadow-lord-dark-nova",
    One("0137"),
    spread(~options={durationMs: 3000.0}, ()),
    ~condition=isTarget,
  ),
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
  boss.mappedCast(
    "shadow-lord-nightfall-slash",
    [
      ("A424", "shadow-lord-nightfall-slash.rightLeftBack"),
      ("A425", "shadow-lord-nightfall-slash.rightLeftFront"),
      ("A426", "shadow-lord-nightfall-slash.leftRightBack"),
      ("A427", "shadow-lord-nightfall-slash.leftRightFront"),
    ],
    Decide(warnFor(10000.0)),
  ),
  onCast(
    "lordly-shadow-umbra-smash",
    {abilityId: One("9F53")},
    callout("lordly-shadow-umbra-smash.smashDodge", ~options=Data.infoFor(3000.0)),
    ~suppressMs=1000.0,
  ),
  boss.cast(
    "shadow-lord-doom-arc",
    ["9F66"],
    callout("common.bleedAoe", ~options=Data.infoFor(14000.0)),
  ),
]->Array.concat(
  JeunoCleave.rules(
    ~id="shadow-lord-unbridled-rage",
    ~source=boss.name,
    ~abilityId="9F67",
    ~markerId="01D7",
    ~durationMs=3000.0,
    ~field={
      read: state => state.rage,
      write: (state, rage) => {...state, rage},
    },
    (),
  ),
)

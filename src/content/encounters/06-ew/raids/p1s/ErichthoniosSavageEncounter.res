open EncounterDefinition

type shackle = {id: string, name: string, expiresAtMs: float}
type state = {close: Null.t<shackle>, far: Null.t<shackle>}
type player = {
  matches: string => bool,
  isRole: string => bool,
  hasCapability: string => bool,
  isJob: string => bool,
}
type world = {player: player}
type effect = {targetId: string, target: string, effectId: string, count: string, durationMs: float}
type context = {event: effect, world: world, state: state, nowMs: float}
type jobContext = {world: world}

@module("#src/content/CombatContext.res.js")
external shouldWarnForPhysicalTankBuster: jobContext => bool = "shouldWarnForPhysicalTankBuster"

let source = "Erichthonios"
let initialState = () => {close: Null.null, far: Null.null}
let fourfold = matchEffects([
  ("B45", "fourfoldClose1"),
  ("B46", "fourfoldClose2"),
  ("B47", "fourfoldClose3"),
  ("B6B", "fourfoldClose4"),
  ("B48", "fourfoldFar1"),
  ("B49", "fourfoldFar2"),
  ("B4A", "fourfoldFar3"),
  ("B6C", "fourfoldFar4"),
])
let name = name => name == "" ? "???" : name
let personal = ({event, world}: context) => world.player.matches(event.targetId)

let pairedShackles = (close, far, durationMs, world: world) => {
  let options = {severity: Info, durationMs}
  if world.player.matches(close.id) {
    silentAlert("farShacklesOn", {...options, values: dict{"far": far.name}})
  } else if world.player.matches(far.id) {
    silentAlert("closeShacklesOn", {...options, values: dict{"close": close.name}})
  } else {
    authoredAlert(
      "shacklesOn",
      ~options={...options, values: dict{"close": close.name, "far": far.name}},
    )
  }
}

let shackle = ({event, state, world, nowMs}: context): decision<state> => {
  let isClose = event.effectId == "AB6"
  let recipient = {
    id: event.targetId,
    name: name(event.target),
    expiresAtMs: nowMs +. event.durationMs,
  }
  let close = isClose ? Null.make(recipient) : state.close
  let far = isClose ? state.far : Null.make(recipient)
  let durationMs = Math.max(1.0, event.durationMs -. 2000.0)
  let alerts = if world.player.matches(recipient.id) {
    [
      authoredAlert(
        isClose ? "closeShacklesOnYou" : "farShacklesOnYou",
        ~options={durationMs: durationMs},
      ),
    ]
  } else {
    []
  }
  let next = switch (close->Null.toOption, far->Null.toOption) {
  | (Some(close), Some(far)) if close.expiresAtMs > nowMs && far.expiresAtMs > nowMs =>
    alerts->Array.push(pairedShackles(close, far, durationMs, world))
    initialState()
  | _ => {
      close: isClose ? Null.make(recipient) : Null.null,
      far: isClose ? Null.null : Null.make(recipient),
    }
  }
  {state: next, alerts}
}

let warnFireOrIce = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.effectId == "AB3" ? "hitByRed" : "hitByBlue")],
}
let warnFireOrLight = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.count == "14C" ? "standOnLight" : "standOnFire")],
}
let warnTime = ({event, world}: context): decision<state> => {
  let cue = world.player.matches(event.targetId)
    ? authoredAlert("oppositeParty")
    : authoredAlert("oppositePlayer", ~options={values: dict{"player": name(event.target)}})
  {alerts: [cue]}
}
let warnFourfold = ({event}: context): decision<state> =>
  switch fourfold.get(event.effectId) {
  | None => {}
  | Some(key) => {
      alerts: [authoredAlert(key, ~options={durationMs: Math.max(1.0, event.durationMs)})],
    }
  }

let rules = [
  bindTimelineCue({
    id: "tile-positions",
    on: {
      kind: TimelineCue,
      beforeMs: 3000.0,
      eventId: Many([
        "fight/opening/first-element-1353",
        "fight/opening/second-element-1464",
        "fight/opening/third-element-1573",
        "fight/opening/first-element-3586",
        "fight/opening/second-element-3696",
        "fight/opening/third-element-3806",
      ]),
    },
    alert: authoredAlert("tilePositions", ~options={severity: Info}),
  }),
  onCast("raidwide", {abilityId: Many(["662A", "6616", "6617"]), source}, aoe()),
  onCast(
    "flail-left-right",
    {abilityId: One("65F6"), source},
    leftThenRight({speechKey: "global.leftThenRightSpeech"}),
  ),
  onCast(
    "flail-right-left",
    {abilityId: One("65F7"), source},
    rightThenLeft({speechKey: "global.rightThenLeftSpeech"}),
  ),
  onCast(
    "flail-out-in",
    {abilityId: Many(["65F8", "65F9"]), source},
    callout("flailOutIn", ~options={speechKey: "global.outThenInSpeech"}),
  ),
  onCast(
    "flail-in-out",
    {abilityId: Many(["65FA", "65FB"]), source},
    callout("flailInOut", ~options={speechKey: "global.inThenOutSpeech"}),
  ),
  onCast(
    "heavy-hand",
    {abilityId: One("6629"), source},
    tankBuster({}),
    ~options={condition: shouldWarnForPhysicalTankBuster},
  ),
  onCast("pitiless-grace", {abilityId: One("660E"), source}, callout("graceFlail")),
  onCast("pitiless-purgation", {abilityId: One("660F"), source}, callout("purgationFlail")),
  onCast(
    "intemperate-bottom",
    {abilityId: One("661F"), source},
    callout("bottomFirst", ~options={severity: Info}),
  ),
  onCast(
    "intemperate-top",
    {abilityId: One("6620"), source},
    callout("topFirst", ~options={severity: Info}),
  ),
  bindEffect({
    id: "hot-cold-spell",
    eventKind: GainsEffect,
    match: {effectId: Many(["AB3", "AB4"])},
    condition: personal,
    postRun: warnFireOrIce,
  }),
  bindEffect({
    id: "powerful-fire-light",
    eventKind: GainsEffect,
    match: {effectId: One("893")},
    postRun: warnFireOrLight,
  }),
  bindEffect({
    id: "shackles-of-time",
    eventKind: GainsEffect,
    match: {effectId: One("AB5")},
    postRun: warnTime,
  }),
  bindEffect({
    id: "aetherial-shackles",
    eventKind: GainsEffect,
    match: {effectId: Many(["AB6", "AB7"])},
    postRun: shackle,
  }),
  bindEffect({
    id: "fourfold-shackles",
    eventKind: GainsEffect,
    match: {effectId: Many(["B45", "B46", "B47", "B6B", "B48", "B49", "B4A", "B6C"])},
    condition: personal,
    postRun: warnFourfold,
  }),
]

let encounter = define({
  id: "ew-raid-p1s",
  zoneId: Zone("3EB"),
  initialState,
  triggers: rules,
})

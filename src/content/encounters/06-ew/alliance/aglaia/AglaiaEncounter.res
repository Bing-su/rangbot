open EncounterDefinition

type stackColor = {orange: bool, atMs: float}
type state = {
  cleaves: dict<bool>,
  seenBeacon: bool,
  brokenWorldUntilMs: float,
  smelting: bool,
  arrow: bool,
  stackColor: Null.t<stackColor>,
  lineExecution: Null.t<string>,
}
type stateContext = {state: state}
type stateTime = {state: state, nowMs: float}
type namedTarget = {target: string}
type namedContext = {state: state, event: namedTarget}
type ability = {abilityId: string}
type abilityContext = {state: state, event: ability, nowMs: float}
type line = {...ActionExecutions.fields, target: string}
type lineContext = {state: state, event: line, nowMs: float}
type personalContext = {state: state, event: targetEvent, world: targetWorld}
external executionFields: line => ActionExecutions.fields = "%identity"

let byregotCast = castFrom("Byregot")
let emissaryCast = castFrom("Rhalgr's Emissary")
let rhalgr = "Rhalgr"
let rhalgrCast = castFrom(rhalgr)
let azeyma = "Azeyma"
let azeymaCast = castFrom(azeyma)
let naldthal = "Nald'thal"
let naldthalCast = castFrom(naldthal)
let lion = "Lion of Aglaia"
let lioness = "Lioness of Aglaia"
let lineWaitMs = 500.0
let info = {severity: Info}
let flames = {durationMs: 6000.0}
let flamesInfo = {...info, durationMs: 6000.0}

let initialState = (): state => {
  cleaves: Dict.make(),
  seenBeacon: false,
  brokenWorldUntilMs: 0.0,
  smelting: false,
  arrow: false,
  stackColor: Null.null,
  lineExecution: Null.null,
}

let setPersonalCleave = (state, id, personal) => {
  let cleaves = Dict.copy(state.cleaves)
  cleaves->Dict.set(id, personal)
  {...state, cleaves}
}

let pairedCleave = (id, source, abilityId) => {
  let match: castMatch = {abilityId: One(abilityId), source}
  [
    bindAbility({
      id: id ++ "-on-you",
      eventKind: StartsUsing,
      match,
      condition: ({event, world}: personalContext) => isTarget({event, world}),
      updateState: ({state}: personalContext) => setPersonalCleave(state, id, true),
    }),
    bindAbility({
      id,
      eventKind: StartsUsing,
      match,
      delayMs: Fixed(300.0),
      suppressMs: Fixed(1000.0),
      postRun: ({state}: stateContext) => {
        let alert =
          state.cleaves->Dict.get(id) == Some(true)
            ? authoredAlert("global.tankCleaveOnYou")
            : authoredAlert("global.avoidTankCleaves", ~options=info)
        {state: setPersonalCleave(state, id, false), alerts: [alert]}
      },
    }),
  ]
}

let cleaveRules =
  [
    ("destructive-bolt", rhalgr, "70B4"),
    ("wardens-warmth", azeyma, "709F"),
    ("stygian-tenet", naldthal, "711D"),
  ]->Array.flatMap(((id, source, abilityId)) => pairedCleave(id, source, abilityId))

let heavenTrial = ({state, event}: namedContext): decision<state> => {
  let stack =
    event.target == ""
      ? authoredAlert("global.stackMarker")
      : authoredAlert("global.stackOnPlayer", ~options={values: dict{"player": event.target}})
  {state: {...state, smelting: false}, alerts: state.smelting ? [] : [stack]}
}

let confirmColor = (state, orange, nowMs) => {
  ...state,
  arrow: false,
  stackColor: Null.make({orange, atMs: nowMs}),
}

let farAbove = ({state, event, nowMs}: abilityContext): decision<state> => {
  let orange = event.abilityId == "73AB"
  let alerts = switch (orange, state.arrow) {
  | (false, true) => [authoredAlert("dropMarkerOutside")]
  | (false, false) => [authoredAlert("ignoreFakeStack", ~options=info)]
  | (true, true) => [authoredAlert("ignoreFakeArrow", ~options=info)]
  | _ => []
  }
  {state: confirmColor(state, orange, nowMs), alerts}
}

let hearthAbove = ({state, event, nowMs}: abilityContext): decision<state> => {
  let orange = event.abilityId == "73CB" || event.abilityId == "741B"
  let alert = switch (orange, state.arrow) {
  | (true, true) => authoredAlert("outIgnoreArrow", ~options=flamesInfo)
  | (true, false) => authoredAlert("global.getOut", ~options=flamesInfo)
  | (false, true) => authoredAlert("underDropMarker", ~options=flames)
  | (false, false) => authoredAlert("underIgnoreStack", ~options=flamesInfo)
  }
  {state: confirmColor(state, orange, nowMs), alerts: [alert]}
}

let lineKey = event => ActionExecutions.actionExecutionKey(executionFields(event))

let farFlungFire = ({state, event, nowMs}: lineContext): decision<state> =>
  switch state.stackColor->Null.toOption {
  | Some(color) if nowMs -. color.atMs <= lineWaitMs *. 2.0 =>
    let key = event.target == "" ? "lineStack" : "lineStackOn"
    let alerts = color.orange
      ? [authoredAlert(key, ~options={values: dict{"player": event.target}})]
      : []
    {state: {...state, stackColor: Null.null}, alerts}
  | _ => {diagnostic: InsufficientEvidence}
  }

let encounter = define({
  id: "ew-alliance-aglaia",
  zoneId: Zone("41E"),
  initialState,
  triggers: [
    byregotCast("ordeal-of-thunder", One("7176"), aoe()),
    byregotCast("byregots-strike", One("725A"), knockback(~options=info, ())),
    byregotCast("strike-lightning", One("7167"), callout("knockbackLightning")),
    byregotCast("byregots-ward", One("7175"), tankCleave()),
    byregotCast("reproduce", One("716B"), callout("dodgeGlowing", ~options=info)),
    emissaryCast("destructive-static", One("70E0"), getBehind()),
    emissaryCast("bolts-from-blue", One("70E3"), aoe()),
    emissaryCast("destructive-strike", One("70D9"), tankCleave()),
    rhalgrCast("lightning-reign", One("70A5"), aoe()),
  ]
  ->Array.concat(cleaveRules)
  ->Array.concat([
    bindAbility({
      id: "rhalgr-beacon",
      eventKind: StartsUsing,
      match: {abilityId: One("70B8"), source: rhalgr},
      delayMs: Fixed(5000.0),
      postRun: ({state}: stateContext) => {
        state: {...state, seenBeacon: true},
        alerts: [authoredAlert(state.seenBeacon ? "knockbackOrbs" : "global.knockback")],
      },
    }),
    onCast(
      "lightning-storm",
      {abilityId: One("70BA"), source: rhalgr},
      spread(),
      ~options={condition: isTarget},
    ),
    bindAbility({
      id: "broken-world",
      eventKind: StartsUsing,
      match: {abilityId: One("70A6"), source: rhalgr},
      updateState: ({state, nowMs}: stateTime) => {...state, brokenWorldUntilMs: nowMs +. 20000.0},
    }),
    bindAbility({
      id: "hand-of-destroyer-blue",
      eventKind: StartsUsing,
      match: {abilityId: One("70A9"), source: rhalgr},
      postRun: ({state, nowMs}: stateTime) => {
        alerts: [authoredAlert(nowMs < state.brokenWorldUntilMs ? "redHalfAway" : "redHalf")],
      },
    }),
    rhalgrCast("hand-of-destroyer-red", One("70A8"), callout("blueHalf")),
    rhalgrCast("red-portal", One("70AC"), callout("nearRedPortal")),
    bindAbilitySources({
      id: "double-immolation",
      eventKind: StartsUsing,
      match: {abilityId: One("71D7"), sources: Many([lion, lioness])},
      response: aoe(),
    }),
    onCast("under-then-out", {abilityId: One("71D2"), source: lioness}, callout("underLionessOut")),
    onCast("out-then-under", {abilityId: One("71D0"), source: lion}, callout("outUnderLioness")),
    azeymaCast("wardens-prominence", One("70A0"), aoe()),
    azeymaCast("solar-wings", One("7081"), callout("frontBack")),
    azeymaCast("fleeting-spark", One("709C"), getBehind()),
    azeymaCast("sublime-sunset", One("7098"), callout("awayFromOrb")),
    naldthalCast("naldthal-raidwide", Many(["70E8", "70E9", "7121"]), aoe()),
    naldthalCast("flames-out", One("73A4"), callout("global.getOut", ~options=flames)),
    naldthalCast("flames-under", One("73A5"), callout("getUnder", ~options=flames)),
    bindMarker({
      id: "smelting",
      eventKind: HeadMarker,
      match: {markerId: One("00ED")},
      condition: ({event, world}: personalContext) => isTarget({event, world}),
      updateState: ({state}: personalContext) => {...state, smelting: true},
      alert: authoredAlert("proteanOnYou"),
    }),
    bindAbilitySources({
      id: "heavens-trial",
      eventKind: StartsUsing,
      match: {abilityId: One("711F"), sources: Many(["Thal", naldthal])},
      postRun: heavenTrial,
    }),
    naldthalCast("golden-tenet", One("711B"), sharedTankBuster()),
    bindMarker({
      id: "deepest-pit",
      eventKind: HeadMarker,
      match: {markerId: One("0154")},
      condition: ({event, world}: personalContext) => isTarget({event, world}),
      updateState: ({state}: personalContext) => {...state, arrow: true},
    }),
    bindAbility({
      id: "far-above-deep-below",
      eventKind: StartsUsing,
      match: {abilityId: Many(["73AA", "73AB"]), source: naldthal},
      postRun: farAbove,
    }),
    bindAbility({
      id: "hearth-above-flight-below",
      eventKind: StartsUsing,
      match: {abilityId: Many(["73CA", "73CC", "73CB", "741B"]), source: naldthal},
      postRun: hearthAbove,
    }),
    bindAbility({
      id: "far-flung-fire",
      eventKind: ActionEffect,
      match: {abilityId: One("73AC"), source: "Nald"},
      condition: ({state, event}: lineContext) =>
        state.lineExecution->Null.toOption != Some(lineKey(event)),
      updateState: ({state, event}: lineContext) => {
        ...state,
        lineExecution: Null.make(lineKey(event)),
      },
      delayMs: Fixed(lineWaitMs),
      postRun: farFlungFire,
    }),
    naldthalCast("blue-quadrant", Many(["73BF", "741D"]), callout("blueQuadrant", ~options=flames)),
    naldthalCast(
      "orange-quadrant",
      Many(["73C0", "741C"]),
      callout("orangeQuadrant", ~options=flames),
    ),
    naldthalCast("hell-of-fire-front", One("72B7"), getBehind()),
    naldthalCast("hell-of-fire-back", One("72B9"), callout("goFront")),
    bindAbility({
      id: "magmatic-spell",
      eventKind: StartsUsing,
      match: {abilityId: One("712D"), source: "Soul Vessel"},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("stackGroups", ~options=info),
    }),
  ]),
})

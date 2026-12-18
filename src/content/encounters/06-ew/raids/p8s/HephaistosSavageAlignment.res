open EncounterDefinition
module Fight = HephaistosSavageState
module Compass = Fight.Compass
type state = Fight.state
type context = Fight.context
type namedTarget = Fight.namedTarget
let source = Fight.source
let personal = Fight.personal

let firstEffects = matchCounts([
  ("1DC", "fire"),
  ("1DE", "ice"),
  ("1E0", "stack"),
  ("1E2", "spread"),
])
let shownEffects = matchAbility([
  ("79C0", "spread"),
  ("79BF", "stack"),
  ("79BD", "fire"),
  ("79BE", "ice"),
])
let purple: countedEffectMatch = {effectId: One("9F8"), count: One("209")}
let info = {severity: Info}

let opposite = effect =>
  switch effect {
  | "fire" => "ice"
  | "ice" => "fire"
  | "stack" => "spread"
  | _ => "stack"
  }

let warnBlaze = ({state, event}: context): decision<state> => {
  let side = event.abilityId == "79D7" ? "right" : "left"
  let key = switch state.alignmentFollowup->Null.toOption {
  | Some(follow) => "alignment." ++ side ++ "-" ++ follow
  | None => "side." ++ side
  }
  {state: {...state, alignmentFollowup: Null.null}, alerts: [authoredAlert(key)]}
}

let newInverse = ({state, event}: context) => !(state.inverse->Array.includes(event.targetId))
let warnInverse = ({state, event}: context): decision<state> => {
  state: {...state, inverse: state.inverse->Array.concat([event.targetId])},
  alerts: [authoredAlert("reversed", ~options={...info, values: dict{"player": event.target}})],
}

let newTarget = ({state, event}: context) =>
  !(state.alignmentTargets->Array.some(target => target.id == event.targetId))
let rememberTarget = (context: context): decision<state> => {
  let {state, event} = context
  let target: namedTarget = {id: event.targetId, name: event.target}
  let alerts = personal(context) ? [authoredAlert("alignmentOnYou")] : []
  {state: {...state, alignmentTargets: state.alignmentTargets->Array.concat([target])}, alerts}
}

let warnTargets = ({state}: context): decision<state> => {
  let targets =
    state.alignmentTargets->Array.toSorted((left, right) => String.compare(left.name, right.name))
  let alerts = switch (targets->Array.get(0), targets->Array.get(1)) {
  | (Some(first), Some(second)) => [
      silentAlert(
        "alignmentTargets",
        {...info, values: dict{"player1": first.name, "player2": second.name}},
      ),
    ]
  | _ => []
  }
  {state: {...state, alignmentTargets: []}, alerts}
}

let warnFirst = ({state, event}: context): decision<state> => {
  let reversed = state.inverse->Array.includes(event.targetId)
  switch firstEffects.get(event.count) {
  | None => {}
  | Some(effect)
    if !state.seenAlignmentResolution && !reversed && (effect == "stack" || effect == "spread") => {
      state: {...state, alignmentFollowup: Null.make(opposite(effect))},
      alerts: [authoredAlert("alignment.bait-" ++ effect)],
    }
  | Some(effect) =>
    let action = reversed ? opposite(effect) : effect
    {
      alerts: [
        authoredAlert("alignment.first-" ++ action, ~options={severity: reversed ? Alarm : Alert}),
      ],
    }
  }
}

let warnSecond = ({state, event}: context): decision<state> => {
  let alerts = switch shownEffects.get(event.abilityId) {
  | Some(effect) if state.seenAlignmentResolution => [
      authoredAlert("alignment.second-" ++ opposite(effect)),
    ]
  | _ => []
  }
  {state: {...state, seenAlignmentResolution: true}, alerts}
}

let warnRow = ({event}: context): decision<state> =>
  switch Compass.measured(event.y) {
  | Some(y) if Math.abs(y -. 85.0) < 2.0 => {alerts: [authoredAlert("secondRow", ~options=info)]}
  | Some(y) if Math.abs(y -. 95.0) < 2.0 => {alerts: [authoredAlert("frontRow", ~options=info)]}
  | _ => {}
  }

let rules = [
  bindAbility({
    id: "ashing-blaze",
    eventKind: StartsUsing,
    match: {abilityId: Many(["79D7", "79D8"]), source},
    postRun: warnBlaze,
  }),
  bindEffect({
    id: "inverse-magics",
    eventKind: GainsEffect,
    match: {effectId: One("D15")},
    condition: newInverse,
    postRun: warnInverse,
  }),
  bindCountedEffect({
    id: "alignment-targets-collect",
    eventKind: GainsEffect,
    match: purple,
    condition: newTarget,
    postRun: rememberTarget,
  }),
  bindCountedEffect({
    id: "alignment-purple-targets",
    eventKind: GainsEffect,
    match: purple,
    delayMs: Fixed(300.0),
    suppressMs: Fixed(5000.0),
    postRun: warnTargets,
  }),
  bindCountedEffect({
    id: "alignment-first",
    eventKind: GainsEffect,
    match: {effectId: One("9F8"), count: Many(firstEffects.keys)},
    postRun: warnFirst,
  }),
  bindAbility({
    id: "alignment-second",
    eventKind: ActionEffect,
    match: {abilityId: Many(shownEffects.keys), source},
    suppressMs: Fixed(8000.0),
    postRun: warnSecond,
  }),
  bindAbility({
    id: "end-of-days",
    eventKind: StartsUsing,
    match: {abilityId: One("7A8B")},
    postRun: warnRow,
  }),
]

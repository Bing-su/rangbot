open EncounterDefinition
open! SouthHornState
module Rules = SouthHornRules

let trioAndFrozen = starsTrio->Array.concat(["Frozen Phobos"])
let hasLocalTarget = (targets: array<target>, world: Input.world) =>
  targets->Array.some(({id}) => world.player.matches(id))
let targetNames = (targets: array<target>) =>
  switch targets->Array.slice(~start=0, ~end=3) {
  | [first, second, third] =>
    Some(dict{"first": first.name, "second": second.name, "third": third.name})
  | _ => None
  }

let sliceStart = bindAbilitySources({
  id: "dead-stars-slice-and-strike-start",
  eventKind: StartsUsing,
  match: {sources: Many(trioAndFrozen), abilityId: One("A605")},
  condition: ({state}: context) => state.starTargets.volley != Combined,
  updateState: ({state}: context) => {
    ...state,
    starTargets: {volley: Combined, slice: [], fire: dict{}},
  },
})

let deadStarsSliceMark_condition = ({event, state}: context) =>
  state.starTargets.slice->Array.length < 3 &&
    !(state.starTargets.slice->Array.some(({id}) => id == event.targetId))

let deadStarsSliceMark_postRun = ({event, state, world}: context): decision<state> => {
  let targets = state.starTargets
  let slice = targets.slice->Array.concat([{id: event.targetId, name: event.target}])
  let next = {...state, starTargets: {...targets, slice}}
  switch targetNames(slice) {
  | None => {state: next}
  | Some(_) if hasLocalTarget(slice, world) =>
    let key = targets.volley == Slice ? "global.tankCleaveOnYou" : "starsCleaveAvoidLineStack"
    {state: next, alerts: [authoredAlert(key)]}
  | Some(_) if targets.volley == Combined => {state: next}
  | Some(values) => {
      state: next,
      alerts: [authoredAlert("starsCleaves", ~options={...Rules.info, values})],
    }
  }
}
let deadStarsCleaveResolved_condition = ({state}: context) => state.starTargets.volley == Slice
let deadStarsCleaveResolved_updateState = ({state}: context) => {
  ...state,
  starTargets: {...state.starTargets, slice: []},
}
let deadStarsFirestrike_condition = ({event, state}: context) =>
  !(state.starTargets.fire->Dict.has(event.sourceId))

let appendTarget = (targets, event: event) =>
  Input.collect(targets, event.sourceId, {id: event.targetId, name: event.target})

let lineStacks = values => authoredAlert("starsLineStacks", ~options={...Rules.info, values})

let deadStarsFirestrike_postRun = ({event, state, world}: context): decision<state> => {
  let fire = appendTarget(state.starTargets.fire, event)
  let next = {...state, starTargets: {...state.starTargets, fire}}
  let strikes = fire->Dict.valuesToArray
  switch targetNames(strikes) {
  | None => {state: next}
  | Some(_) if hasLocalTarget(strikes, world) => {
      state: next,
      alerts: [authoredAlert("starsLineStackOnYou")],
    }
  | Some(values) => {state: next, alerts: [lineStacks(values)]}
  }
}

type volleyCapture = {complete: bool}
let combinedFire = bindPositionCastSourcesDecision({
  id: "dead-stars-firestrike-with-cleaves",
  eventKind: ActionEffect,
  match: {sources: Many(trioAndFrozen), abilityId: One("A607")},
  condition: ({event, state}: captured<volleyCapture>) =>
    state.starTargets.volley != Combined || !(state.starTargets.fire->Dict.has(event.sourceId)),
  updateState: ({event, state}: captured<volleyCapture>) => {
    let fire = state.starTargets.volley == Combined ? state.starTargets.fire : dict{}
    {
      ...state,
      starTargets: {...state.starTargets, volley: Combined, fire: appendTarget(fire, event)},
    }
  },
  capture: ({state}: captured<volleyCapture>) => {
    complete: state.starTargets.fire->Dict.keysToArray->Array.length == 3,
  },
  delayMs: Fixed(100.0),
  postRun: ({capture, state, world}: captured<volleyCapture>) => {
    if !capture.complete || state.starTargets.volley != Combined {
      None
    } else {
      let strikes = state.starTargets.fire->Dict.valuesToArray
      switch targetNames(strikes) {
      | None => None
      | Some(_) if hasLocalTarget(strikes, world) => Some(Rules.alert("starsLineStackAvoidCleave"))
      | Some(_) if hasLocalTarget(state.starTargets.slice, world) => None
      | Some(values) => Some({alerts: [lineStacks(values)]})
      }
    }
  },
})

let rules = [
  sliceStart,
  bindMarker({
    id: "dead-stars-slice-mark",
    eventKind: HeadMarker,
    match: {markerId: One("01D7")},
    condition: deadStarsSliceMark_condition,
    postRun: deadStarsSliceMark_postRun,
  }),
  bindAbilitySources({
    id: "dead-stars-cleave-resolved",
    eventKind: ActionEffect,
    match: {sources: Many(starsTrio), abilityId: One("A602")},
    condition: deadStarsCleaveResolved_condition,
    updateState: deadStarsCleaveResolved_updateState,
  }),
  bindAbilitySources({
    id: "dead-stars-firestrike",
    eventKind: ActionEffect,
    match: {sources: Many(starsTrio), abilityId: One("A604")},
    condition: deadStarsFirestrike_condition,
    postRun: deadStarsFirestrike_postRun,
  }),
  combinedFire,
]

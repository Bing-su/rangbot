open EncounterDefinition
open! MadState
module Rules = MadRules
module Forsaken = MadForsakenStrategy
open MadPhase

let pathMarkers: matchTable<pathMarker> = matchMarkers([
  ("02CB", (Stack: pathMarker)),
  ("02CC", Spread),
  ("02CD", Cone),
])
let inP2 = ({state}: context) => state.phase == P2
let update = (state: state, path: pathOfLight) => {...state, path}
let personalMarker = (path: pathOfLight, world) =>
  playerEntry(world, path.marks)->Option.map(mark => mark.marker)
let localMarker = (path, world) => personalMarker(path, world)->Option.mapOr("unmarked", markerKey)
let stackNames = (path: pathOfLight, world: Input.world) =>
  path.marks
  ->Dict.toArray
  ->Array.filterMap(((id, {marker, name})) =>
    marker == Stack && name != "" && !world.player.matches(id) ? Some(name) : None
  )
let rememberGroupMark = (path: pathOfLight, target, round) =>
  switch round->Null.toOption {
  | Some(1) => {...path, firstMarks: addUnique(path.firstMarks, target)}
  | Some(2) => {...path, secondMarks: addUnique(path.secondMarks, target)}
  | _ => path
  }
let thirdTowerStackSide = (path, world) => {
  let members = switch Forsaken.pathGroup(path, world) {
  | Some({group: B, members}) => members
  | _ => []
  }
  Forsaken.priorityTowerSide(path, world, members, Stack)->Option.map(side =>
    side == "left" ? "leftOuter" : "rightInner"
  )
}
let preview = {...Rules.info, durationMs: 9000.0}
let firstTower = (path: pathOfLight, world: Input.world, strategy) => {
  let marker = localMarker(path, world)
  let role = world.player.role()
  if marker == "stack" {
    switch role {
    | Some(role) if strategy != "none" =>
      let values =
        role == "dps"
          ? dict{"side": "right", "position": "inner"}
          : dict{"side": "left", "position": "outer"}
      authoredAlert("firstStrategyStack", ~options={...preview, values})
    | _ => authoredAlert("firstPathStack", ~options=preview)
    }
  } else {
    let partners =
      path.marks
      ->Dict.toArray
      ->Array.filterMap(((id, mark)) =>
        switch (role, world.actor(Some(id)).role()) {
        | (Some(role), Some(partner))
          if mark.marker == Stack && mark.name != "" && (role == "dps") == (partner == "dps") =>
          Some(mark.name)
        | _ => None
        }
      )
    let players = partners->Array.length > 0 ? partners : stackNames(path, world)
    if players->Array.length == 0 {
      withValues(
        authoredAlert("pathOddMarker", ~options=preview),
        dict{"round": Numeric(1.0), "marker": Text(marker)},
      )
    } else {
      authoredAlert(
        "firstPathPartners",
        ~options={...preview, values: dict{"marker": marker, "players": players->Array.join(", ")}},
      )
    }
  }
}
let evenTower = (path, world, round, strategy) =>
  switch Forsaken.strategyTower(path, world, round, strategy) {
  | Some(assignment) => assignment
  | None =>
    let marker = localMarker(path, world)
    let round = Rules.numeric(round)
    let (key, values) =
      marker == "unmarked"
        ? ("pathEvenBait", dict{"round": round})
        : ("pathEvenMarker", dict{"round": round, "marker": Text(marker)})
    withValues(authoredAlert(key, ~options=preview), values)
  }
let oddTower = (path, world, round, strategy) =>
  switch Forsaken.strategyTower(path, world, round, strategy) {
  | Some(assignment) => assignment
  | None =>
    let marker = localMarker(path, world)
    if marker == "stack" {
      let side = round == 3 && strategy == "none" ? thirdTowerStackSide(path, world) : None
      switch side {
      | Some(side) => authoredAlert("pathThirdStackSide", ~options={values: dict{"side": side}})
      | None =>
        let others = stackNames(path, world)
        let round = Rules.numeric(round)
        let (key, values) =
          others->Array.length == 0
            ? ("pathOddStack", dict{"round": round})
            : ("pathOddStacks", dict{"round": round, "players": Text(others->Array.join(", "))})
        withValues(authoredAlert(key), values)
      }
    } else {
      withValues(
        authoredAlert("pathOddMarker"),
        dict{"round": Rules.numeric(round), "marker": Text(marker)},
      )
    }
  }
let endingBait = (path, world, round, future, strategy) => {
  let time = future ? "future" : "past"
  switch round->Null.toOption {
  | Some(9) => authoredAlert("pathFinal." ++ time)
  | Some((3 | 5 | 7) as round) =>
    switch Forsaken.strategyEndingBait(path, world, round, strategy, time) {
    | Some(alert) => alert
    | None =>
      let marker = localMarker(path, world)
      let others = marker == "stack" ? stackNames(path, world) : []
      let (key, values) =
        others->Array.length == 0
          ? ("pathBaitMarker", dict{"time": time, "marker": marker})
          : ("pathBaitStacks", dict{"time": time, "players": others->Array.join(", ")})
      authoredAlert(key, ~options={values: values})
    }
  | _ => authoredAlert("pathPrepareBait")
  }
}

let pathOpening_condition = ({state} as context: context) =>
  inP2(context) && state.path.nextRound->Null.toOption->Option.isNone
let setRound = round =>
  ({state}: context) => update(state, {...state.path, nextRound: Null.make(round)})
let pathTowerImpact_updateState = ({state}: context) =>
  switch state.path.nextRound->Null.toOption {
  | Some(round) if round <= 8 => update(state, {...state.path, nextRound: Null.make(round + 1)})
  | _ => state
  }
let pathFirstTowerResolution_condition = ({state} as context: context) =>
  // The full opening set of marks identifies the first tower before its outcomes resolve.
  inP2(context) &&
  state.path.nextRound->Null.toOption == Some(1) &&
  state.path.firstMarks->Array.length == 8
let pathMarkerObserved_updateState = ({event, state, world}: context) =>
  switch (world.actor(Some(event.targetId)).id, pathMarkers.get(event.markerId)) {
  | (Some(target), Some(marker)) =>
    let path = rememberGroupMark(state.path, target, state.path.nextRound)
    update(state, {...path, marks: Input.collect(path.marks, target, {marker, name: event.target})})
  | _ => state
  }
let pathMarkerCleared_updateState = ({event, state, world}: context) =>
  switch world.actor(Some(event.targetId)).id {
  | Some(target) if state.path.marks->Dict.has(target) =>
    update(state, {...state.path, marks: Input.remove(state.path.marks, target)})
  | _ => state
  }
let pathTowerPreview_condition = ({state} as context: context) =>
  inP2(context) &&
  switch state.path.nextRound->Null.toOption {
  | None | Some(1) => isYou(context)
  | Some(2 | 4 | 6) => true
  | _ => false
  }
let pathTowerPreview_postRun = ({state, world, context}: context) =>
  switch state.path.nextRound->Null.toOption {
  | None =>
    let values = dict{"marker": localMarker(state.path, world)}
    Some(Rules.alerts([authoredAlert("pathPersonalMarker", ~options={...preview, values})]))
  | Some(1) => Some(Rules.alerts([firstTower(state.path, world, context.options.forsaken)]))
  | Some((2 | 4 | 6) as round) =>
    Some(Rules.alerts([evenTower(state.path, world, round, context.options.forsaken)]))
  | _ => None
  }
let pathLastTowerPreview_condition = ({state} as context: context) =>
  inP2(context) && state.path.nextRound->Null.toOption == Some(8)
let pathLastTowerPreview_postRun = ({state, world, context}: context) =>
  Rules.alerts([evenTower(state.path, world, 8, context.options.forsaken)])
let pathEndingBait_postRun = ({state, world, event, context}: context) =>
  Rules.alerts([
    endingBait(
      state.path,
      world,
      state.path.nextRound,
      event.abilityId == "BAD2",
      context.options.forsaken,
    ),
  ])
let pathBowtieTankLimitBreak_condition = ({state, world, context} as input: context) =>
  inP2(input) &&
  world.player.isRole("tank") &&
  state.path.nextRound->Null.toOption == Some(8) &&
  context.options.forsaken == "bowtie"
let pathEndingFollowup_postRun = ({event, state, world, context}: context) =>
  switch state.path.nextRound->Null.toOption {
  | Some(9) if event.abilityId == "BADC" => Some(Rules.alert("global.getBehind"))
  | Some((3 | 5 | 7) as round) =>
    Some(Rules.alerts([oddTower(state.path, world, round, context.options.forsaken)]))
  | _ => None
  }

let rules = [
  bindAbility({
    id: "path-opening",
    eventKind: ActionEffect,
    match: {source: kefka, abilityId: One("BABC")},
    condition: pathOpening_condition,
    updateState: setRound(1),
  }),
  bindExecution({
    id: "path-tower-impact",
    eventKind: ActionExecution,
    match: {source: kefka, abilityId: One("BABE")},
    condition: inP2,
    suppressMs: Fixed(1000.0),
    updateState: pathTowerImpact_updateState,
  }),
  bindExecution({
    id: "path-first-tower-resolution",
    eventKind: ActionExecution,
    match: {source: kefka, abilityId: Many(["BABF", "BAC0", "BAC1", "BAC2"])},
    condition: pathFirstTowerResolution_condition,
    updateState: setRound(2),
  }),
  bindMarker({
    id: "path-marker-observed",
    eventKind: HeadMarker,
    match: {markerId: Many(["02CB", "02CC", "02CD"])},
    condition: inP2,
    updateState: pathMarkerObserved_updateState,
  }),
  bindEffect({
    id: "path-marker-cleared",
    eventKind: LosesEffect,
    match: {effectId: One("13DB")},
    condition: inP2,
    updateState: pathMarkerCleared_updateState,
  }),
  bindMarkerDecision({
    id: "path-tower-preview",
    eventKind: HeadMarker,
    match: {markerId: Many(["02CB", "02CC", "02CD"])},
    condition: pathTowerPreview_condition,
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: pathTowerPreview_postRun,
  }),
  bindAbility({
    id: "path-last-tower-preview",
    eventKind: ActionEffect,
    match: {source: kefka, abilityId: Many(["BABF", "BAC0", "BAC1", "BAC2"])},
    condition: pathLastTowerPreview_condition,
    delayMs: Fixed(100.0),
    suppressMs: Fixed(10000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: pathLastTowerPreview_postRun,
  }),
  bindAbility({
    id: "path-ending-bait",
    eventKind: ActionEffect,
    match: {source: kefka, abilityId: Many(["BAD2", "BAD3"])},
    condition: inP2,
    delayMs: Fixed(1700.0),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: endKefkaPhase},
    postRun: pathEndingBait_postRun,
  }),
  bindAbility({
    id: "path-bowtie-tank-limit-break",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: Many(["BAD2", "BAD3"])},
    condition: pathBowtieTankLimitBreak_condition,
    delayMs: Computed(Rules.beforeCastEnds(3000.0)),
    suppressMs: Fixed(1000.0),
    task: {cancelOn: endKefkaPhase},
    alert: authoredAlert("tankLimitBreak", ~options={severity: Alarm}),
  }),
  bindAbilityDecision({
    id: "path-ending-followup",
    eventKind: StartsUsing,
    match: {source: kefka, abilityId: Many(["BADC", "BADD"])},
    condition: inP2,
    suppressMs: Fixed(1000.0),
    postRun: pathEndingFollowup_postRun,
  }),
]

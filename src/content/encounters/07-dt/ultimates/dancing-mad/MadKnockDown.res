open EncounterDefinition
open! MadState
module Rules = MadRules
open MadPhase

let knockDownSources = Many([exdeath, kefka])
let stackRole = (world: Input.world, target) =>
  switch target->Null.toOption {
  | None => None
  | Some(target) if world.player.matches(target) => Some(true)
  | Some(target) =>
    switch (world.actor(Some(target)).role(), world.player.role()) {
    | (Some(theirs), Some(mine)) => Some((theirs == "dps") == (mine == "dps"))
    | _ => None
    }
  }
let knockDownMark_postRun = ({state, world, event}: context): option<Rules.decision> =>
  switch world.actor(Some(event.targetId)).id {
  | None => None
  | Some(target) =>
    let target = Null.make(target)
    let stack = stackRole(world, target)
    let next = {...state, knockDown: {...state.knockDown, target}}
    if state.knockDown.secondStack {
      let key = switch stack {
      | Some(true) => "knockDownStackMiddle"
      | Some(false) => "global.getTowers"
      | None => "knockDownCheck"
      }
      Some({state: next, alerts: [authoredAlert(key)]})
    } else {
      let followup = switch stack {
      | Some(true) => "stack"
      | Some(false) => "towers"
      | None => "check"
      }
      let alert = authoredAlert(
        "knockDownPuddle",
        ~options={...Rules.info, durationMs: 2600.0, values: dict{"followup": followup}},
      )
      Some({state: next, alerts: [alert]})
    }
  }
let knockDownPuddles_postRun = ({state, world}: context): option<Rules.decision> =>
  if !state.knockDown.firstPuddleSeen {
    Some({state: {...state, knockDown: {...state.knockDown, firstPuddleSeen: true}}})
  } else {
    stackRole(world, state.knockDown.target)->Option.map(stack => {
      let key = stack ? "knockDownStackThenTowers" : "knockDownTowersThenStack"
      Rules.alerts([authoredAlert(key, ~options={durationMs: 2800.0})])
    })
  }
let knockDownFirstImpact_condition = ({state} as context: context) =>
  inP3(context) && !state.knockDown.secondStack
let knockDownFirstImpact_updateState = ({state}: context) => {
  ...state,
  knockDown: {...state.knockDown, secondStack: true},
}
let knockDownBlizzard_postRun = ({state, world, event}: context): Rules.decision => {
  let alerts =
    stackRole(world, state.knockDown.target) == Some(true)
      ? []
      : [
          authoredAlert(
            "knockDownKeepMoving",
            ~options={...Rules.info, durationMs: event.castTimeMs},
          ),
        ]
  {state: {...state, knockDown: {...state.knockDown, blizzardStarted: true}}, alerts}
}
let knockDownStackMove_condition = ({state, world} as context: context) =>
  inP3(context) &&
  state.knockDown.blizzardStarted &&
  stackRole(world, state.knockDown.target) == Some(true)

let rules = [
  bindMarkerDecision({
    id: "knock-down-mark",
    eventKind: HeadMarker,
    match: {markerId: One("00A1")},
    condition: inP3,
    suppressMs: Fixed(1000.0),
    postRun: knockDownMark_postRun,
  }),
  bindAbilitySourcesDecision({
    id: "knock-down-puddles",
    eventKind: StartsUsing,
    match: {sources: knockDownSources, abilityId: One("BB0D")},
    condition: inP3,
    suppressMs: Fixed(1000.0),
    postRun: knockDownPuddles_postRun,
  }),
  bindAbility({
    id: "knock-down-first-impact",
    eventKind: ActionEffect,
    match: {source: chaos, abilityId: One("BB02")},
    condition: knockDownFirstImpact_condition,
    updateState: knockDownFirstImpact_updateState,
  }),
  bindAbility({
    id: "knock-down-blizzard",
    eventKind: StartsUsing,
    match: {source: exdeath, abilityId: One("BB11")},
    condition: inP3,
    postRun: knockDownBlizzard_postRun,
  }),
  bindAbility({
    id: "knock-down-stack-move",
    eventKind: ActionEffect,
    match: {source: chaos, abilityId: One("BB03")},
    condition: knockDownStackMove_condition,
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("knockDownKeepMoving", ~options={severity: Info, durationMs: 3200.0}),
  }),
]

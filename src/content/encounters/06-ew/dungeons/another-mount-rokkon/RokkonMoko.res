open EncounterDefinition
module Fight = RokkonState
module Stacks = RokkonStacks
type state = Fight.state
type context = Fight.context

let boss = "Moko the Restless"
let invocationEffects: effectMatch = {effectId: Many(["E1A", "E1B"])}
type hitKind = Opening | Followup
type hit = {kind: hitKind, rotation: Fight.rotation}
type rotation = {
  count: string,
  rotation: Fight.rotation,
  opening: (string, string),
  followup: (string, string),
}
let setup = (count, direction, color, opening, followup) => {
  count,
  rotation: {direction, color},
  opening,
  followup,
}
let rotations = [
  setup("24C", "back", "red", ("85B0", "85E4"), ("85B4", "85E8")),
  setup("24D", "left", "red", ("85B1", "85E5"), ("85B5", "85E9")),
  setup("24E", "front", "red", ("85B2", "85E6"), ("85B6", "85EA")),
  setup("24F", "right", "red", ("85B3", "85E7"), ("85B7", "85EB")),
  setup("250", "back", "blue", ("85BA", "85EE"), ("85BE", "85F2")),
  setup("251", "left", "blue", ("85BB", "85EF"), ("85BF", "85F3")),
  setup("252", "front", "blue", ("85BC", "85F0"), ("85C0", "85F4")),
  setup("253", "right", "blue", ("85BD", "85F1"), ("85C1", "85F5")),
]
let hits =
  rotations->Array.flatMap(setup => [
    (setup.opening, {kind: Opening, rotation: setup.rotation}),
    (setup.followup, {kind: Followup, rotation: setup.rotation}),
  ])

let kasumiAfterOpening = (first, second, third, opening) =>
  switch (first, second, third) {
  | (Some(first), Some(second), None) if first != opening => Some((first, second))
  | (Some(first), Some(second), Some(third)) if first == opening => Some((second, third))
  | _ => None
  }

let rotationValues = (rotation: Fight.rotation) =>
  dict{"direction": rotation.direction, "color": rotation.color}
let kasumiWarning = (round: array<Fight.rotation>) =>
  switch (round->Array.get(0), round->Array.get(1), round->Array.get(2)) {
  | (Some(first), None, _) => [
      authoredAlert("kasumiOpening", ~options={durationMs: 10000.0, values: rotationValues(first)}),
    ]
  | (_, Some(second), None) => [
      authoredAlert("kasumiPreview", ~options={severity: Info, values: rotationValues(second)}),
    ]
  | (Some(first), Some(second), Some(third)) =>
    let values = dict{
      "direction": first.direction,
      "color": first.color,
      "secondDirection": second.direction,
      "secondColor": second.color,
      "thirdDirection": third.direction,
      "thirdColor": third.color,
    }
    [authoredAlert("kasumiSequence", ~options={severity: Info, durationMs: 10000.0, values})]
  | _ => []
  }

let tripleKasumi_postRun = ({state, event}: context): decision<state> =>
  switch rotations->Array.find(setup => setup.count == event.count) {
  | Some({rotation}) if state.kasumi->Array.length < 3 =>
    let kasumi = state.kasumi->Array.concat([rotation])
    {state: {...state, kasumi, kasumiFollowups: Null.null}, alerts: kasumiWarning(kasumi)}
  | _ => {}
  }

let tripleKasumiFollowup_postRun = (hits: matchTable<hit>) =>
  ({state, event}: context): decision<state> =>
    switch hits.get(event.abilityId) {
    | None => {}
    | Some(hit) =>
      let first = state.kasumi->Array.get(0)
      let second = state.kasumi->Array.get(1)
      let third = state.kasumi->Array.get(2)
      let prior = state.kasumiFollowups->Null.toOption
      let followups =
        hit.kind == Opening ? kasumiAfterOpening(first, second, third, hit.rotation) : None
      let (expected, last) = switch prior {
      | Some((second, third)) => (Some(second), Some(third))
      | None => (second, third)
      }
      // Without the opening impact, the short slash must distinguish the second from the third.
      let secondLanded =
        hit.kind == Followup &&
        expected == Some(hit.rotation) &&
        (Option.isSome(prior) || last != Some(hit.rotation))
      let warning = secondLanded ? last : followups->Option.map(((first, _)) => first)
      let alerts =
        warning->Option.mapOr([], rotation => [
          authoredAlert("kasumiFollowup", ~options={values: rotationValues(rotation)}),
        ])
      {state: {...state, kasumi: [], kasumiFollowups: followups->Null.fromOption}, alerts}
    }

let mokoFireLines_postRun = ({state, event}: context): decision<state> => {
  if state.fireLines->Array.includes(event.location) || state.fireLines->Array.length >= 2 {
    {}
  } else {
    let fireLines = state.fireLines->Array.concat([event.location])
    let next = {...state, fireLines}
    if fireLines->Array.length != 2 {
      {state: next}
    } else {
      let north = fireLines->Array.includes("2F")
      let east = fireLines->Array.includes("2D") == north
      let direction = (north ? "N" : "S") ++ (east ? "E" : "W")
      {
        state: next,
        alerts: [
          authoredAlert(
            CompassGeometry.directionMessageKey(direction),
            ~options={durationMs: 5000.0},
          ),
        ],
      }
    }
  }
}

let mokoInvocationStatus_updateState = ({state, event}: context) => {
  ...state,
  invocation: Stacks.collectStatus(state.invocation, event),
}
let mokoInvocation_condition = ({state}: context) => !state.invocationAnnounced
let mokoInvocation_postRun = ({state, world, context}: context): decision<state> =>
  switch Stacks.stackSequence(state.invocation, "E1B", "E1A", world, context.options.stackOrder) {
  | None => {}
  | Some(groups) => {
      state: {...state, invocationAnnounced: true, invocationFollowup: Null.make(groups.second)},
      alerts: [Stacks.groupSequence(groups, ~durationMs=5000.0)],
    }
  }
let mokoInvocationFollowup_postRun = ({state}: context): decision<state> =>
  switch state.invocationFollowup->Null.toOption {
  | None => {}
  | Some(group) => {
      state: {...state, invocationFollowup: Null.null},
      alerts: [Stacks.groupWarning(group, ~severity=Info, ())],
    }
  }

let rules = (savage, idFor: CriterionActions.idFor) => {
  let counts = rotations->Array.map(rotation => rotation.count)
  let hits = CriterionActions.actionTable(savage, hits)
  [
    bindCountedEffect({
      id: "triple-kasumi",
      eventKind: GainsEffect,
      match: {effectId: One("B9A"), count: Many(counts)},
      postRun: tripleKasumi_postRun,
    }),
    bindExecution({
      id: "triple-kasumi-followup",
      eventKind: ActionExecution,
      match: {abilityId: Many(hits.keys), source: boss},
      suppressMs: Fixed(1000.0),
      postRun: tripleKasumiFollowup_postRun(hits),
    }),
    bindMapEffect({
      id: "moko-fire-lines",
      eventKind: MapEffect,
      match: {flags: One("00100020"), location: Many(["2C", "2D", "2E", "2F"])},
      postRun: mokoFireLines_postRun,
    }),
    bindEffect({
      id: "moko-invocation-status",
      eventKind: GainsEffect,
      match: invocationEffects,
      updateState: mokoInvocationStatus_updateState,
    }),
    bindEffect({
      id: "moko-invocation",
      eventKind: GainsEffect,
      match: invocationEffects,
      condition: mokoInvocation_condition,
      delayMs: Fixed(500.0),
      suppressMs: Fixed(1000.0),
      postRun: mokoInvocation_postRun,
    }),
    bindExecution({
      id: "moko-invocation-followup",
      eventKind: ActionExecution,
      match: {abilityId: Many([idFor("85DC"), idFor("85DD")])},
      suppressMs: Fixed(1000.0),
      postRun: mokoInvocationFollowup_postRun,
    }),
  ]
}

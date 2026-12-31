open EncounterDefinition

type order = First | Second | Third
type wingOrder = {first: Null.t<string>, second: Null.t<string>, third: Null.t<string>}
type state = {
  openingOriginMs: Null.t<float>,
  finalSuperchainCount: Null.t<int>,
  pendingSuperchainImpactMs: Null.t<float>,
  wings: wingOrder,
}
type stateContext = {state: state}
type wingMarker = {markerId: string}
type markerContext = {state: state, event: wingMarker}
type wing = {order: order, safe: string}

let empty = () => {first: Null.null, second: Null.null, third: Null.null}

let plan = matchMarkers([
  ("01A5", {order: First, safe: "right"}),
  ("01A6", {order: First, safe: "left"}),
  ("01A7", {order: Second, safe: "right"}),
  ("01A8", {order: Second, safe: "left"}),
  ("01B1", {order: Third, safe: "right"}),
  ("01B2", {order: Third, safe: "left"}),
])

let flankCallout = (safe, length) =>
  authoredAlert(safe == "left" ? "leftFlank" : "rightFlank", ~options={durationMs: length})

let recordWing = (wings, {order, safe}: wing) =>
  switch order {
  | First if Option.isNone(wings.first->Null.toOption) => Some({...wings, first: Null.make(safe)})
  | Second if Option.isNone(wings.second->Null.toOption) =>
    Some({...wings, second: Null.make(safe)})
  | Third if Option.isNone(wings.third->Null.toOption) => Some({...wings, third: Null.make(safe)})
  | _ => None
  }

let collect = ({event, state}: markerContext): decision<state> =>
  switch plan.get(event.markerId) {
  | None => {}
  | Some(marker) =>
    switch recordWing(state.wings, marker) {
    | None => {}
    | Some(wings) =>
      let alerts = []
      switch (wings.first->Null.toOption, wings.second->Null.toOption, wings.third->Null.toOption) {
      | (Some(first), Some(second), Some(third)) =>
        alerts->Array.push(
          authoredAlert(
            "threeWings",
            ~options={
              severity: Info,
              durationMs: 5500.0,
              values: dict{"first": first, "second": second, "third": third},
            },
          ),
        )
      | _ => ()
      }
      if marker.order == First {
        alerts->Array.push(flankCallout(marker.safe, 7000.0))
      }
      {state: {...state, wings}, alerts}
    }
  }

let warn = (safe): decision<state> =>
  switch safe->Null.toOption {
  | None => {}
  | Some(safe) => {alerts: [flankCallout(safe, 3000.0)]}
  }

let clear = ({state}: stateContext) => {...state, wings: empty()}

let rules = source => {
  let firstWing: executionMatch = {abilityId: Many(["82C1", "82C2"]), source}
  [
    bindAbility({
      id: "clear-wings",
      eventKind: StartsUsing,
      match: asCastMatch(firstWing),
      updateState: clear,
    }),
    bindMarker({
      id: "collect-wings",
      eventKind: HeadMarker,
      match: {markerId: Many(plan.keys)},
      postRun: collect,
    }),
    bindExecution({
      id: "second-wing",
      eventKind: ActionExecution,
      match: firstWing,
      suppressMs: Fixed(5000.0),
      postRun: ({state}: stateContext) => warn(state.wings.second),
    }),
    bindExecution({
      id: "third-wing",
      eventKind: ActionExecution,
      match: {abilityId: Many(["82C3", "82C4"]), source},
      suppressMs: Fixed(5000.0),
      postRun: ({state}: stateContext) => warn(state.wings.third),
    }),
    bindExecution({
      id: "complete-wings",
      eventKind: ActionExecution,
      match: {abilityId: Many(["82C5", "82C6"]), source},
      updateState: clear,
    }),
  ]
}

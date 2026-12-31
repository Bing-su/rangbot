open EncounterDefinition
module Fight = R4sState
module Replicas = R4sReplicas
module Evidence = PositionEvidence
type state = Fight.state
type context = Fight.context

type twilightCapture = {sequence: int, dueAtMs: float}
type midnightCapture = {sequence: int, generation: Null.t<float>}
type sequenceCapture = {sequence: int}
type twilight = Fight.captured<twilightCapture>
type midnight = Fight.captured<midnightCapture>
type second = Fight.captured<sequenceCapture>

let midnightAlert = (evidence: option<Fight.midnightOpening>, mech) =>
  switch evidence {
  | Some({cardinals, adds}) =>
    let safe = cardinals == (adds == "wings") ? "Cardinals" : "Intercards"
    authoredAlert(
      "midnightCombo",
      ~options={values: dict{"safe": safe, "adds": adds, "mech": mech}},
    )
  | _ => authoredAlert("starMechanic" ++ mech)
  }

let twilightMarkers: extraControlMatch = {
  category: One("0197"),
  param1: Many(["11D6", "11D7", "11D8", "11D9"]),
}
let gathering = (state: state) =>
  state.phase == "twilight" &&
    switch state.twilight {
    | Gathering(_) => true
    | AwaitingSpecial(_) | Finished => false
    }
let cleaves = (state: state) =>
  switch state.twilight {
  | Gathering(entries) => entries
  | AwaitingSpecial(_) | Finished => []
  }
let rememberTwilight = ({state, event, world}: context) => {
  let actor = world.actor(Some(event.id))
  switch actor.id {
  | Some(id) if !(cleaves(state)->Array.some(cleave => actor.matches(cleave.id))) =>
    let cleave: Fight.cleave = {
      id,
      generation: actor.generation->Null.fromOption,
      first: event.param1 == "11D6" || event.param1 == "11D8",
      side: event.param1 == "11D6" || event.param1 == "11D7" ? "right" : "left",
    }
    {...state, twilight: Gathering(cleaves(state)->Array.concat([cleave]))}
  | _ => state
  }
}
let captureTwilight = ({state, nowMs}: twilight): twilightCapture => {
  sequence: state.sabbathSequence,
  dueAtMs: nowMs +. 100.0,
}
let twilightReady = ({state}: twilight) => gathering(state) && cleaves(state)->Array.length == 4
let currentTwilight = ({state, capture}: twilight) =>
  gathering(state) && state.sabbathSequence == capture.sequence

let asReference = (cleave: Fight.cleave): Evidence.reference => {
  id: cleave.id,
  generation: cleave.generation,
}
let requestTwilight = ({state, world}: twilight) =>
  ReplicaPosition.replicaRequest(
    cleaves(state)->Array.map(cleave => Null.make(asReference(cleave))),
    Fight.evidenceWorld(world),
    Some("position"),
  )

let warnTwilight = (context: twilight): decision<state> => {
  let {state, world, capture} = context
  let placed = cleaves(state)->Array.filterMap(cleave =>
    ReplicaPosition.replicaPoint(
      asReference(cleave),
      Fight.evidenceWorld(world),
      context.query,
      Some("position"),
    )
    ->Option.flatMap(Replicas.replicaDirection)
    ->Option.map(direction => {
      Replicas.id: cleave.id,
      generation: cleave.generation,
      first: cleave.first,
      side: cleave.side,
      direction,
    })
  )
  let first = Replicas.twilightSafe(placed, true)
  let second = Replicas.twilightSafe(placed, false)
  let next = {
    ...state,
    twilight: second->Option.mapOr(Fight.Finished, dir => Fight.AwaitingSpecial(dir)),
  }
  let expiresAtMs = capture.dueAtMs +. 9000.0
  switch (first, second) {
  | (Some(first), Some(second)) => {
      state: next,
      alerts: [
        authoredAlert(
          "twilightSequence",
          ~options={expiresAtMs, values: dict{"first": first, "second": second}},
        ),
      ],
    }
  | _ => {
      state: next,
      diagnostic: InsufficientEvidence,
      alerts: [authoredAlert("twilightBait", ~options={expiresAtMs: expiresAtMs})],
    }
  }
}

let captureMidnight = ({state, event, world}: midnight): midnightCapture => {
  sequence: state.sabbathSequence,
  generation: world.actor(Some(event.id)).generation->Null.fromOption,
}
let midnightFirstReady = ({state}: midnight) => state.phase == "midnight"
let midnightSecondReady = ({state}: second) => state.phase == "midnight"
let currentMidnight = ({state, capture}: midnight) =>
  state.phase == "midnight" && state.sabbathSequence == capture.sequence
let currentSecond = ({state, capture}: second) =>
  state.phase == "midnight" && state.sabbathSequence == capture.sequence

let midnightReplica = ({event, capture}: midnight): Evidence.reference => {
  id: event.id,
  generation: capture.generation,
}

let requestMidnight = (context: midnight) =>
  ReplicaPosition.replicaRequest(
    [Null.make(midnightReplica(context))],
    Fight.evidenceWorld(context.world),
    Some("position"),
  )

let resolveMidnight = (context: midnight): decision<state> => {
  let {state, event, world} = context
  let direction =
    ReplicaPosition.replicaPoint(
      midnightReplica(context),
      Fight.evidenceWorld(world),
      context.query,
      Some("position"),
    )->Option.flatMap(Replicas.replicaDirection)
  switch direction {
  | Some(direction) => {
      state: {
        ...state,
        midnightFirst: Null.make({
          Fight.cardinals: Replicas.isCardinal(direction),
          adds: event.param1 == "11D3" ? "wings" : "gun",
        }),
      },
    }
  | None => {diagnostic: InsufficientEvidence}
  }
}

let captureSecond = ({state}: second): sequenceCapture => {sequence: state.sabbathSequence}
let resolveSecond = ({state, event}: second): decision<state> => {
  state: {...state, midnightSecond: Null.make(event.param1 == "11D4" ? "wings" : "gun")},
}

let warnFirstBurst = ({state, event}: context): decision<state> => {
  let mech = event.abilityId == "962B" ? "partners" : "spread"
  {alerts: [midnightAlert(state.midnightFirst->Null.toOption, mech)]}
}
let warnSecondBurst = ({state, event}: context): decision<state> => {
  let mech = event.abilityId == "962B" ? "spread" : "partners"
  let second = switch (state.midnightFirst->Null.toOption, state.midnightSecond->Null.toOption) {
  | (Some(first), Some(adds)) => Some({Fight.cardinals: !first.cardinals, adds})
  | _ => None
  }
  {alerts: [midnightAlert(second, mech)]}
}

let rules = [
  bindExtraControl({
    id: "twilight-collect",
    eventKind: ActorControlExtra,
    match: twilightMarkers,
    condition: ({state}: context) => gathering(state),
    updateState: rememberTwilight,
  }),
  bindExtraPosition({
    id: "twilight-directions",
    eventKind: ActorControlExtra,
    match: twilightMarkers,
    capture: captureTwilight,
    condition: twilightReady,
    delayMs: Fixed(100.0),
    suppressMs: Fixed(1000.0),
    guard: currentTwilight,
    request: requestTwilight,
    task: {key: _ => "twilight", cancelOn: {triggerId: One("wicked-special")}},
    postRun: warnTwilight,
  }),
  bindExtraPosition({
    id: "midnight-first",
    eventKind: ActorControlExtra,
    match: {category: One("0197"), param1: Many(["11D1", "11D3"])},
    capture: captureMidnight,
    condition: midnightFirstReady,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    guard: currentMidnight,
    request: requestMidnight,
    postRun: resolveMidnight,
  }),
  bindExtraPosition({
    id: "midnight-second",
    eventKind: ActorControlExtra,
    match: {category: One("0197"), param1: Many(["11D2", "11D4"])},
    capture: captureSecond,
    condition: midnightSecondReady,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    guard: currentSecond,
    postRun: resolveSecond,
  }),
  bindAbility({
    id: "midnight-first-burst",
    eventKind: StartsUsing,
    match: {abilityId: Many(["962B", "962C"]), source: "Wicked Thunder"},
    delayMs: Fixed(200.0),
    postRun: warnFirstBurst,
  }),
  bindExecution({
    id: "midnight-second-burst",
    eventKind: ActionExecution,
    match: {abilityId: Many(["962B", "962C"]), source: "Wicked Thunder"},
    suppressMs: Fixed(1000.0),
    postRun: warnSecondBurst,
  }),
]

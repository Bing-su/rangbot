open EncounterDefinition
module Fight = WickedThunderSavageState
module Replicas = WickedThunderSavageReplicas
module Evidence = PositionEvidence
type state = Fight.state
type context = Fight.context

type twilightCapture = {sequence: int, dueAtMs: float}
type midnightCapture = {sequence: int, generation: Null.t<float>}
type sequenceCapture = {sequence: int}
type twilight = Fight.captured<twilightCapture>
type midnight = Fight.captured<midnightCapture>
type second = Fight.captured<sequenceCapture>

let boss = Fight.boss
let midnightAlert = (cardinals, adds, mech) =>
  switch (cardinals->Null.toOption, adds->Null.toOption) {
  | (Some(cardinals), Some(adds)) =>
    let safe = cardinals == (adds == "wings") ? "Cardinals" : "Intercards"
    authoredAlert(
      "midnightCombo",
      ~options={values: dict{"safe": safe, "adds": adds, "mech": mech}},
    )
  | _ => authoredAlert("starMechanic" ++ mech)
  }

let collectingTwilight = ({state}: context) => state.phase == "twilight" && !state.twilightResolved
let rememberTwilight = ({state, event, world}: context) => {
  let actor = world.actor(Some(event.id))
  switch actor.id {
  | Some(id) if !(state.twilightCleaves->Array.some(cleave => actor.matches(cleave.id))) =>
    let cleave: Fight.cleave = {
      id,
      generation: actor.generation->Null.fromOption,
      first: event.param1 == "11D6" || event.param1 == "11D8",
      side: event.param1 == "11D6" || event.param1 == "11D7" ? "right" : "left",
    }
    {...state, twilightCleaves: state.twilightCleaves->Array.concat([cleave])}
  | _ => state
  }
}
let captureTwilight = ({state, nowMs}: twilight): twilightCapture => {
  sequence: state.sabbathSequence,
  dueAtMs: nowMs +. 100.0,
}
let twilightReady = ({state}: twilight) =>
  state.phase == "twilight" && !state.twilightResolved && state.twilightCleaves->Array.length == 4
let currentTwilight = ({state, capture}: twilight) =>
  state.phase == "twilight" && state.sabbathSequence == capture.sequence && !state.twilightResolved

let asReference = (cleave: Fight.cleave): Evidence.reference => {
  id: cleave.id,
  generation: cleave.generation,
}
let requestTwilight = ({state, world}: twilight) =>
  ReplicaPosition.replicaRequest(
    state.twilightCleaves->Array.map(cleave => Null.make(asReference(cleave))),
    Fight.evidenceWorld(world),
    Some("position"),
  )

let warnTwilight = (context: twilight): decision<state> => {
  let {state, world, capture} = context
  let placed = state.twilightCleaves->Array.filterMap(cleave =>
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
    twilightResolved: true,
    twilightCleaves: [],
    twilightSecond: second->Null.fromOption,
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
        midnightCardinalsFirst: Null.make(Replicas.isCardinal(direction)),
        midnightFirst: Null.make(event.param1 == "11D3" ? "wings" : "gun"),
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
  {alerts: [midnightAlert(state.midnightCardinalsFirst, state.midnightFirst, mech)]}
}
let warnSecondBurst = ({state, event}: context): decision<state> => {
  let mech = event.abilityId == "962B" ? "spread" : "partners"
  let cardinals =
    state.midnightCardinalsFirst->Null.toOption->Option.map(value => !value)->Null.fromOption
  {alerts: [midnightAlert(cardinals, state.midnightSecond, mech)]}
}

let rules = [
  bindExtraControl({
    id: "twilight-collect",
    eventKind: ActorControlExtra,
    match: {category: One("0197"), param1: Many(["11D6", "11D7", "11D8", "11D9"])},
    condition: collectingTwilight,
    updateState: rememberTwilight,
  }),
  bindExtraPosition({
    id: "twilight-directions",
    eventKind: ActorControlExtra,
    match: {category: One("0197"), param1: Many(["11D6", "11D7", "11D8", "11D9"])},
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
  bindAbility({
    id: "midnight-second-burst",
    eventKind: ActionEffect,
    match: {abilityId: Many(["962B", "962C"]), source: "Wicked Thunder"},
    suppressMs: Fixed(1000.0),
    postRun: warnSecondBurst,
  }),
]

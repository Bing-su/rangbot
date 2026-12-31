open EncounterDefinition

type direction = | @as("in") In | @as("out") Out
type resolution = Advance(direction) | Reversal
type impact = {abilityId: string, direction: direction}
type trace = {opening: direction, directions: Null.t<array<direction>>}
type sequence = Idle | Tracing(trace) | Resolving({remaining: array<impact>, uncertain: bool})
type state = {sequence: sequence}

type castEvent = {abilityId: string}
type actionEvent = ActionExecutions.fields
type context<'event> = {event: 'event, state: state, world: ObservedCombat.world}

let directionValue = (value: direction) => (value :> string)

let source = "Ruminator"
let indicatorCount = 4

let resolutions = matchAbility([
  ("68FE", Advance(Out)),
  ("68FF", Advance(In)),
  ("6923", Reversal),
  ("6924", Reversal),
])

let advanceOut = "6900"
let advanceIn = "6901"
let reversalOut = "6637"
let reversalIn = "6638"

let directionKey = direction =>
  switch direction {
  | In => "global.getIn"
  | Out => "global.getOut"
  }

let followUp = (resolution, direction) => {
  let abilityId = switch (resolution, direction) {
  | (Advance(_), Out) => advanceOut
  | (Advance(_), In) => advanceIn
  | (Reversal, Out) => reversalOut
  | (Reversal, In) => reversalIn
  }
  {abilityId, direction}
}

let initialState = () => {sequence: Idle}

let inCombat = (context: context<'event>) =>
  ObservedCombat.observedInCombat(context.world.combatState(None))

let startTrace = ({event}: context<castEvent>) => {
  let opening = event.abilityId == "68FA" ? Out : In
  {sequence: Tracing({opening, directions: Null.make([])})}
}

let collectIndicator = ({event, state}: context<castEvent>) =>
  switch state.sequence {
  | Idle | Resolving(_) => state
  | Tracing(trace) =>
    switch trace.directions->Null.toOption {
    | None => state
    | Some(directions) =>
      let direction = event.abilityId == "68FC" ? Out : In
      let ordered =
        directions->Array.length < indicatorCount &&
          (directions->Array.length > 0 || direction == trace.opening)
      let directions = ordered ? Null.make(directions->Array.concat([direction])) : Null.null
      {sequence: Tracing({...trace, directions})}
    }
  }

let resolveImpacts = (sequence, abilityId, resolution) => {
  let directions = switch sequence {
  | Tracing(trace) => trace.directions->Null.toOption
  | Idle | Resolving(_) => None
  }
  // Advance IDs corroborate Trace's opening. The source conflicts on the Reversal IDs.
  switch (directions, resolution) {
  | (Some([first, second, third, fourth]), Some(resolution)) =>
    let order = switch resolution {
    | Advance(opening) if first == opening => Some((first, second, third, fourth))
    | Advance(_) => None
    | Reversal => Some((fourth, third, second, first))
    }
    order->Option.map(((first, second, third, fourth)) => (
      {abilityId, direction: first},
      followUp(resolution, second),
      followUp(resolution, third),
      followUp(resolution, fourth),
    ))
  | _ => None
  }
}

let impactArray = ((first, second, third, fourth)) => [first, second, third, fourth]

let startSequence = (context: context<castEvent>): decision<state> => {
  let {event, state} = context
  let resolution = resolutions.get(event.abilityId)
  let announce = inCombat(context)
  switch resolveImpacts(state.sequence, event.abilityId, resolution) {
  | None =>
    let key = switch (state.sequence, resolution) {
    | (Tracing(trace), Some(Advance(opening))) if trace.opening == opening => directionKey(opening)
    | _ => "global.dirUnknown"
    }
    {
      state: initialState(),
      alerts: announce ? [authoredAlert(key)] : [],
      diagnostic: InsufficientEvidence,
    }
  | Some((first, second, third, fourth) as impacts) =>
    let alerts = if announce {
      let sequence = silentAlert(
        "sequence",
        {
          severity: Info,
          durationMs: 5000.0,
          values: dict{
            "first": directionValue(first.direction),
            "second": directionValue(second.direction),
            "third": directionValue(third.direction),
            "fourth": directionValue(fourth.direction),
          },
        },
      )
      [sequence, authoredAlert(directionKey(first.direction))]
    } else {
      []
    }
    {
      state: {sequence: Resolving({remaining: impactArray(impacts), uncertain: false})},
      alerts,
    }
  }
}

let advanceSequence = (context: context<actionEvent>): decision<state> => {
  let {event, state} = context
  let (impacts, uncertain) = switch state.sequence {
  | Resolving({remaining, uncertain}) => (remaining, uncertain)
  | Idle => ([], false)
  | Tracing(_) =>
    // An impact can establish the opening when the resolution cast was missing.
    let order = resolveImpacts(state.sequence, event.abilityId, resolutions.get(event.abilityId))
    (order->Option.mapOr([], impactArray), false)
  }
  let matches = (impact: impact) => impact.abilityId == event.abilityId
  let index = impacts->Array.findIndex(matches)
  if index < 0 {
    {state: initialState()}
  } else {
    let remaining = impacts->Array.slice(~start=index + 1)
    // After a gap, keep the possible later impacts until an observed ID fixes the position.
    let uncertainImpact = (index > 0 || uncertain) && remaining->Array.some(matches)
    let alerts = switch remaining->Array.get(0) {
    | Some(next) if !uncertainImpact && inCombat(context) => [
        authoredAlert(directionKey(next.direction), ~options=info),
      ]
    | _ => []
    }
    let sequence =
      remaining->Array.length == 0 ? Idle : Resolving({remaining, uncertain: uncertainImpact})
    {state: {sequence: sequence}, alerts}
  }
}

let encounter = HuntCasts.encounter(
  ~id="ew-hunt-ruminator",
  ~zones=Zone("3BF"),
  ~rootActor=HuntCasts.identifyActionSource,
  ~initialState,
  [
    bindAbility({
      id: "chitinous-trace",
      eventKind: StartsUsing,
      match: {abilityId: Many(["68FA", "68FB"]), source},
      updateState: startTrace,
    }),
    bindAbility({
      id: "chitinous-indicator",
      eventKind: StartsUsing,
      match: {abilityId: Many(["68FC", "68FD"]), source},
      updateState: collectIndicator,
    }),
    bindAbility({
      id: "chitinous-advance-or-reversal",
      eventKind: StartsUsing,
      match: {abilityId: Many(resolutions.keys), source},
      postRun: startSequence,
    }),
    bindExecution({
      id: "chitinous-impact",
      eventKind: ActionExecution,
      match: {
        abilityId: Many(
          resolutions.keys->Array.concat([advanceOut, advanceIn, reversalOut, reversalIn]),
        ),
        source,
      },
      postRun: advanceSequence,
    }),
    HuntCasts.from(source)("stygian-vapor", One("6902"), aoe()),
  ],
)

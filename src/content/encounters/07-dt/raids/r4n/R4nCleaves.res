open EncounterDefinition
module Evidence = PositionEvidence

type state = R4nState.state
let boss = R4nState.boss
type stateContext = {state: state}
type ability = {abilityId: string, sourceId: string}
type clone = {id: string, param1: string}
type preview = {cleaves: string, count: int, opening: bool, dueAtMs: float}
type spark = {cleaves: string, bossGeneration: float, sequenceKnown: bool, dueAtMs: float}
type context<'event, 'capture> = {
  state: state,
  event: 'event,
  world: Evidence.world,
  nowMs: float,
  capture: 'capture,
  query: option<Evidence.outcome>,
}

let sparkAbilities = Many(["92BC", "92BD", "92BE", "92BF"])
let clones: extraControlMatch = {category: One("0197"), param1: Many(["11D6", "11D8"])}
let cancelOnSpark: taskCancellation = {triggerId: One("sidewise-spark")}
let lifetime = 7300.0

@val @scope("JSON") external encodeKey: array<(string, Null.t<float>)> => string = "stringify"
let cleaveKey = cleaves =>
  cleaves->Array.map((cleave: R4nState.cleave) => (cleave.id, cleave.generation))->encodeKey

let sparkProgressKnown = (state: state, world: Evidence.world) =>
  state.sparkCount >= 2 || state.sparkOpeningKnown || Option.isSome(world.combatStart())

let calcDirections = (cleaves, world, query) => {
  let directions = cleaves->Array.filterMap(cleave =>
    ReplicaPosition.replicaPoint(R4nState.reference(cleave), world, query, Some("heading"))
    ->Option.flatMap(point => point.heading)
    ->Option.map(heading => R4nMechanics.cleaveSafeDirection(heading, cleave.side))
  )
  directions->Array.length == cleaves->Array.length ? Some(directions) : None
}

let requestHeading = (cleaves, world) =>
  ReplicaPosition.replicaRequest(
    cleaves->Array.map(cleave => Null.make(R4nState.reference(cleave))),
    world,
    Some("heading"),
  )

let sparkSide = abilityId => abilityId == "92BC" || abilityId == "92BE" ? "right" : "left"

let sparkCleaves = ({state, event, world}: context<ability, spark>) =>
  if state.cleaves->Array.length == 0 {
    []
  } else {
    let collected = state.cleaves->Array.concat([
      {
        id: event.sourceId,
        side: sparkSide(event.abilityId),
        generation: world.actor(Some(event.sourceId)).generation->Null.fromOption,
      },
    ])
    collected->Array.length == 5 ? collected->Array.slice(~start=-3) : collected
  }

let collectClone = ({event, state, world}: context<clone, unit>) =>
  switch world.actor(Some(event.id)).id {
  | None => state
  | Some(actorId) =>
    let entry: R4nState.cleave = {
      id: actorId,
      side: event.param1 == "11D8" ? "left" : "right",
      generation: world.actor(Some(actorId)).generation->Null.fromOption,
    }
    let collected =
      state.cleaves->Array.some(cleave => cleave.id == actorId)
        ? state.cleaves->Array.map(cleave => cleave.id == actorId ? entry : cleave)
        : state.cleaves->Array.concat([entry])
    {...state, cleaves: collected}
  }

let previewClone = ({state, world, capture, query}: context<clone, preview>): decision<state> => {
  let collected = state.cleaves->Array.slice(~end=capture.count)
  // A reply belongs to the collected prefix. Later observations remain available to the combo.
  let next = capture.opening
    ? {...state, cleaves: state.cleaves->Array.slice(~start=capture.count)}
    : state
  switch calcDirections(collected, world, query) {
  | Some(directions) if directions->Array.length > 0 =>
    let collapsed = R4nMechanics.collapseCleaves(directions)
    let expiresAtMs = capture.dueAtMs +. lifetime
    let alert = switch collapsed {
    | [first] if collected->Array.length == 2 =>
      authoredAlert("twice", ~options={severity: Info, expiresAtMs, values: dict{"dir": first}})
    | _ => R4nMechanics.sequenceAlert(collapsed, ExpiresAt(expiresAtMs))
    }
    {state: next, alerts: [alert]}
  | _ => {state: next, diagnostic: InsufficientEvidence}
  }
}

let sparkPreview = (
  {event, state, world, capture, query} as context: context<ability, spark>,
): decision<state> =>
  if world.actor(Some(event.sourceId)).generation->Option.getOr(-1.0) != capture.bossGeneration {
    {}
  } else {
    let expiresAtMs = capture.dueAtMs +. lifetime
    let options = {severity: Info, expiresAtMs}
    let next = {...state, cleaves: []}
    if !capture.sequenceKnown {
      {state: next, alerts: [authoredAlert("cloneSequenceUnknown", ~options)]}
    } else if state.cleaves->Array.length == 0 {
      let key = sparkSide(event.abilityId) == "right" ? "global.goLeft" : "global.goRight"
      {state: next, alerts: [authoredAlert(key, ~options)]}
    } else {
      switch calcDirections(sparkCleaves(context), world, query) {
      | None => {state: next, diagnostic: InsufficientEvidence}
      | Some(directions) =>
        let collapsed = R4nMechanics.collapseCleaves(directions)
        let alert = switch collapsed {
        | [first] => authoredAlert("stay", ~options={...options, values: dict{"dir": first}})
        | _ => R4nMechanics.sequenceAlert(collapsed, ExpiresAt(expiresAtMs))
        }
        {state: next, alerts: [alert]}
      }
    }
  }

let rules = [
  bindAbility({
    id: "spark-counter",
    eventKind: StartsUsing,
    match: {abilityId: sparkAbilities, source: boss},
    delayMs: Fixed(1000.0),
    postRun: ({state}: stateContext) => {state: {...state, sparkCount: state.sparkCount + 1}},
  }),
  bindExecution({
    id: "spark-counter-recovery",
    eventKind: ActionExecution,
    match: {
      abilityId: Many(["92AD", "92B0", "9B4F", "9B55", "9B56", "9B57", "92AA"]),
      source: boss,
    },
    updateState: ({state, event}: context<ability, unit>) => {
      // Fivefold and the post-flight transition follow the second boss cleave.
      let minimum = switch event.abilityId {
      | "9B56" | "9B57" | "92AA" => 2
      | _ => 1
      }
      {
        ...state,
        sparkCount: max(minimum, state.sparkCount),
        sparkOpeningKnown: true,
        cleaves: minimum > state.sparkCount ? [] : state.cleaves,
      }
    },
  }),
  bindExtraControl({
    id: "clone-collect",
    eventKind: ActorControlExtra,
    match: clones,
    updateState: collectClone,
  }),
  bindExtraPosition({
    id: "clone-preview-unknown",
    eventKind: ActorControlExtra,
    match: clones,
    condition: ({state, world}: context<clone, unit>) =>
      !sparkProgressKnown(state, world) && state.cleaves->Array.length == 1,
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    guard: ({event, state, world}: context<clone, unit>) =>
      state.cleaves->Array.some(cleave => world.actor(Some(event.id)).matches(cleave.id)),
    task: {cancelOn: cancelOnSpark},
    alert: authoredAlert("cloneSequenceUnknown", ~options={severity: Info, durationMs: lifetime}),
  }),
  bindExtraPosition({
    id: "clone-preview",
    eventKind: ActorControlExtra,
    match: clones,
    condition: ({state, world}: context<clone, preview>) =>
      sparkProgressKnown(state, world) &&
      (state.sparkCount < 2 || state.cleaves->Array.length == 2),
    capture: ({state, nowMs}: context<clone, preview>) => {
      cleaves: cleaveKey(state.cleaves),
      count: state.cleaves->Array.length,
      opening: state.sparkCount < 2,
      dueAtMs: nowMs +. 500.0,
    },
    delayMs: Fixed(500.0),
    suppressMs: Fixed(1000.0),
    guard: ({state, capture}: context<clone, preview>) =>
      cleaveKey(state.cleaves->Array.slice(~end=capture.count)) == capture.cleaves,
    request: ({state, world, capture}: context<clone, preview>) =>
      requestHeading(state.cleaves->Array.slice(~end=capture.count), world),
    task: {key: _ => "preview", cancelOn: cancelOnSpark},
    postRun: previewClone,
  }),
  bindPositionCast({
    id: "sidewise-spark",
    eventKind: StartsUsing,
    match: {abilityId: sparkAbilities, source: boss},
    capture: ({state, event, world, nowMs}: context<ability, spark>) => {
      cleaves: cleaveKey(state.cleaves),
      bossGeneration: world.actor(Some(event.sourceId)).generation->Option.getOr(-1.0),
      sequenceKnown: sparkProgressKnown(state, world) &&
      (state.sparkCount < 2 || state.cleaves->Array.length == 4),
      dueAtMs: nowMs,
    },
    guard: ({state, capture}: context<ability, spark>) =>
      cleaveKey(state.cleaves) == capture.cleaves,
    request: (context: context<ability, spark>) =>
      context.capture.sequenceKnown ? requestHeading(sparkCleaves(context), context.world) : None,
    postRun: sparkPreview,
  }),
]

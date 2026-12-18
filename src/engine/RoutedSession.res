module Frame = SessionFrame
type session = Frame.t
type active = RoutedTimeline.active

type diagnostic = {...TimelineState.diagnostic, contentId: string}
type preparedRoute = {
  initialSession: session,
  encounter: Frame.encounter,
  id: string,
  zoneIds: array<string>,
  invocationOffset: float,
}
type preparedRoutes = array<preparedRoute>
type state = {
  sourceId: string,
  sourceSession: session,
  session: session,
  entries: preparedRoutes,
  sessions: array<active>,
  selectedId: option<string>,
  clearedContentIds: array<string>,
  timelineDiagnostics: array<diagnostic>,
}

type stepResult = {outcome: InputAdapter.resultKind, input: SessionInput.t, state: state}

type contentOwner = {contentId: string}
@val @scope("Object")
external ownedDiagnostic: (dict<unit>, TimelineState.diagnostic, contentOwner) => diagnostic =
  "assign"

let routeChange = (contentId, change: Frame.alertChange): Frame.alertChange =>
  switch change {
  | Retract({id}) => Retract({id: RoutedTimeline.contentOwner(contentId, id)})
  | Upsert({id, operation, alert}) =>
    Upsert({
      id: RoutedTimeline.contentOwner(contentId, id),
      operation,
      alert: {...alert, contentId},
    })
  }

let project = (source: session, active: array<active>) => {
  let base = active->Array.get(0)->Option.mapOr(source, current => current.session)
  {
    ...base,
    world: source.world,
    cleared: source.cleared,
    alerts: active->Array.flatMap(({id, session}) =>
      session.alerts->Array.map(alert => {...alert, contentId: id})
    ),
    alertChanges: active->Array.flatMap(({id, session}) =>
      session.alertChanges->Array.map(routeChange(id, _))
    ),
    positionRequests: active->Array.flatMap(({session}) => session.positionRequests),
    contentFailures: active->Array.flatMap(({id, session}) =>
      session.contentFailures->Array.map(failure => {...failure, contentId: id})
    ),
    ruleTrace: active->Array.flatMap(({id, session}) =>
      session.ruleTrace->Array.map(trace => {...trace, contentId: id})
    ),
  }
}

let atTerritory = (state, observation: session, zoneId, prepared: preparedRoute, input): active => {
  let previous =
    state.sessions->Array.find(item =>
      item.id == prepared.id && item.session.zoneId == Some(zoneId)
    )
  let previous = switch previous {
  | Some(current) => current.session
  | None =>
    // A prepared document only needs a fresh context and territory at entry.
    let encounter = {...prepared.encounter, zoneId}
    CombatSession.setContext({...prepared.initialSession, encounter}, observation.context)
  }
  let session = CombatSession.stepObserved(
    {...previous, invocationOffset: prepared.invocationOffset},
    observation,
    input,
  )
  {id: prepared.id, session}
}

let timelineDiagnostics = (active: array<active>) =>
  active->Array.flatMap(({id, session}) =>
    switch session.structured {
    | None => []
    | Some({frame}) =>
      frame.diagnostics->Array.map(diagnostic =>
        ownedDiagnostic(Dict.make(), diagnostic, {contentId: id})
      )
    }
  )

let wasCleared = (session: session) => {
  let running = session.structured->Option.mapOr(false, structured => structured.frame.running)
  session.encounterReset->Option.isSome || (session.cleared && !running)
}

let step = (state: state, input): stepResult => {
  let result = InputAdapter.inputAdapter.step(
    {session: state.sourceSession, sourceId: state.sourceId},
    input,
  )
  let observation = result.state.session
  let active = switch observation.zoneId {
  | None => []
  | Some(zoneId) =>
    state.entries
    ->Array.filter(entry => entry.zoneIds->Array.includes(zoneId))
    ->Array.map(prepared => atTerritory(state, observation, zoneId, prepared, result.input))
  }
  let next = {
    ...state,
    sourceSession: observation,
    session: project(observation, active),
    sessions: active,
    selectedId: active->Array.get(0)->Option.map(active => active.id),
    timelineDiagnostics: timelineDiagnostics(active),
    clearedContentIds: active->Array.filterMap(active =>
      wasCleared(active.session) ? Some(active.id) : None
    ),
  }
  {outcome: result.outcome, input: result.input, state: next}
}

let updateContext = (state: state, context) => {
  let source = CombatSession.setContext(state.sourceSession, context)
  let active = state.sessions->Array.map((entry: active) => {
    ...entry,
    session: CombatSession.setContext(entry.session, context),
  })
  {...state, sourceSession: source, sessions: active, session: project(source, active)}
}

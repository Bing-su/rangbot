type state
type session = SessionFrame.t
type active = {id: string, session: session}
type structured = {frame: TimelineState.frame}
@get external sessions: state => array<active> = "sessions"
@get external sourceId: state => string = "sourceId"
@get external projected: state => session = "session"
@get external zoneId: session => option<string> = "zoneId"
@get external structured: session => option<structured> = "structured"

type options = {atMs?: float, includeHistory?: bool}

type displayRow
@get external getId: TimelineDisplay.displayRow => string = "id"
type displayIdentity = {contentId: string, id: string}
type upcomingIdentity = {contentId: string, key: string, name: string}
type upcomingRow = {...TimelineUpcoming.previewRow, contentId: string, key: string, name: string}
@val @scope("Object")
external routeDisplay: (dict<unit>, TimelineDisplay.displayRow, displayIdentity) => displayRow =
  "assign"
@val @scope("Object")
external routeUpcoming: (TimelineUpcoming.previewRow, upcomingIdentity) => upcomingRow = "assign"

type status = {...TimelineStatus.status, id: string}
type statusId = {id: string}
@val @scope("Object")
external addStatusId: (statusId, TimelineStatus.status) => status = "assign"

type header = {id: string, name: string, elapsedMs: float}
type view = {
  upcoming: array<upcomingRow>,
  display: array<displayRow>,
  header: option<header>,
  active: array<status>,
  key: string,
}

type encounterView = {
  header: option<header>,
  status: option<status>,
  upcoming: array<upcomingRow>,
  display: array<displayRow>,
}
@val @scope("JSON") external jsonKey: 'value => string = "stringify"
@module("./timeline/TimelineRuntime.res.js") @scope("timelineRuntime")
external advanceValidated: (TimelineState.frame, TimelineExecution.input) => TimelineState.frame =
  "step"
@get external documentName: TimelinePlan.timeline => string = "name"

let contentOwner = (id, owner) => jsonKey(("content", id, owner))

let advancePreview = (recorded: TimelineState.frame, options: options) =>
  switch options.atMs {
  // Replay may fall between inputs. The next real observation still starts at the original frame.
  | Some(atMs) if atMs > recorded.atMs && recorded.running =>
    advanceValidated(recorded, Advance({atMs, sequence: None, signals: []}))
  | _ => recorded
  }

let header = (frame: TimelineState.frame, id) =>
  if frame.running {
    let originMs =
      frame.clocks
      ->Array.find(clock => clock.id == "fight")
      ->Option.mapOr(frame.atMs, clock => clock.originMs)
    Some({id, name: documentName(frame.document), elapsedMs: frame.atMs -. originMs})
  } else {
    None
  }

let encounterProjection = (recorded, id, options): encounterView => {
  let frame = advancePreview(recorded, options)
  let projection = TimelineUpcoming.forDisplay(frame)
  let events = TimelinePlan.byId(frame.document)
  let status = TimelineStatus.projectStatus(frame, options.includeHistory->Option.getOr(false))
  let upcoming = projection.rows->Array.map(row => {
    let name = switch events->Map.get(row.eventId) {
    | Some(event) => event.name
    | None => JsError.throwWithMessage("Missing upcoming timeline definition: " ++ row.eventId)
    }
    routeUpcoming(
      TimelineUpcoming.upcomingPreview(row),
      {contentId: id, key: contentOwner(id, row.eventId), name},
    )
  })
  let display = TimelineDisplay.displayProjection(frame, projection)->Array.map(row => {
    let rowId = getId(row)
    let rowId = TimelineDisplay.kind(row) == "choice" ? contentOwner(id, rowId) : rowId
    routeDisplay(Dict.make(), row, {contentId: id, id: rowId})
  })
  {
    header: header(frame, id),
    status: status->Option.map(addStatusId({id: id}, _)),
    upcoming,
    display,
  }
}

let routeTimeline = (state, options: option<options>): view => {
  let options = options->Option.getOr({})
  let views =
    sessions(state)->Array.filterMap(({id, session}) =>
      structured(session)->Option.map(recorded => encounterProjection(recorded.frame, id, options))
    )
  let upcoming = views->Array.flatMap(view => view.upcoming)
  upcoming->Array.sort((left, right) => Float.compare(left.remainingMs, right.remainingMs))
  let active = views->Array.filterMap(view => view.status)
  let key = jsonKey((
    sourceId(state),
    state->projected->zoneId,
    active->Array.map(({id, generation}: status) => (id, generation)),
  ))
  {
    upcoming,
    display: views->Array.flatMap(view => view.display),
    header: views
    ->Array.find(view => Option.isSome(view.header))
    ->Option.flatMap(view => view.header),
    active,
    key,
  }
}

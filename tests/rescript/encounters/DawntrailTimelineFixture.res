module Base = TimelineFixture
module Source = TimelineSourceParity
type raid = {name: string, authored: string, timeline: Base.fixture}
type forecastRow = {eventId: string, remainingMs: float}
type forecastCue = {eventId: string, remainingMs: float, durationMs: float}
type display = {name: string, atMs: float, durationMs: float}
type clock = {id: string, origin: float, start: float, end: float}
type cue = {eventId: string, dueMs: float}

let authored: dict<string> = %raw(
  "import.meta.glob('/src/content/encounters/07-dt/raids/*/timeline.kdl', {eager: true, query: '?raw', import: 'default'})"
)
let source: dict<string> = %raw(
  "import.meta.glob('/tests/fixtures/cactbot/r{1,2,3,4,5,6,8,9,10,11,12}{n,s}.txt', {eager: true, query: '?raw', import: 'default'})"
)
let fixtureText = (files, path) =>
  files->Dict.get(path)->Option.getOrThrow(~message="Missing " ++ path)
let load = name => {
  let kdl = fixtureText(authored, "/src/content/encounters/07-dt/raids/" ++ name ++ "/timeline.kdl")
  let source = fixtureText(source, "/tests/fixtures/cactbot/" ++ name ++ ".txt")
  {name, authored: kdl, timeline: Base.load(name, kdl, source)}
}

let registryEntry = name =>
  EncounterRegistry.registry
  ->Array.find(entry => entry.id == "dt-raid-" ++ name)
  ->Option.getOrThrow(~message="Missing Dawntrail raid " ++ name)
let sessionDocument = name => {
  let entry = registryEntry(name)
  let frame = CombatSession.create(EncounterCompiler.unknown(entry.encounter), None)
  let structured =
    frame.structured->Option.getOrThrow(~message="Missing compiled timeline for " ++ name)
  VerifyContent.document(structured.frame)
}

let check = (raid, title, run) => Vitest.verify(raid ++ " " ++ title, run)
let document = raid => raid.timeline.document
let idle = raid => Base.idle(raid.timeline)
let pull = raid => Base.pull(raid.timeline)
let first = raid => Base.phases(raid.timeline)->Array.get(0)->Option.getOrThrow
let definitions = raid => TimelinePlan.definitions(document(raid))
let rows = raid => raid.timeline.rows
let requireSource = raid => Base.requireSource(raid.timeline)
let equal = Base.equal
let advance = Base.advance
let ability = Base.ability
let cast = Base.cast
let action = Base.action
let combat = Base.combat
let wipe = Base.wipe
let project = (frame, horizonMs, maxRows) => Base.project(frame, horizonMs, Int.toFloat(maxRows))
let forecast = (frame, horizonMs, maxRows) => project(frame, horizonMs, maxRows).rows
let bySuffix = (rows: array<TimelineState.upcomingRow>, suffix) =>
  rows->Array.find(row => row.eventId->String.endsWith(suffix))->Option.map(row => row.remainingMs)
let firstDelay = (rows: array<TimelineState.upcomingRow>) =>
  rows->Array.get(0)->Option.map(row => row.remainingMs)
let lastDelay = (rows: array<TimelineState.upcomingRow>) =>
  rows->Array.get(rows->Array.length - 1)->Option.map(row => row.remainingMs)
let delays = (rows: array<TimelineState.upcomingRow>, fragment) =>
  rows
  ->Array.filter(row => row.eventId->String.includes(fragment))
  ->Array.map(row => row.remainingMs)
let projections = rows =>
  rows->Array.map((row: TimelineState.upcomingRow): forecastRow => {
    eventId: row.eventId,
    remainingMs: row.remainingMs,
  })
let positive = rows =>
  rows
  ->Array.filter((row: TimelineState.upcomingRow) => row.remainingMs > 0.0)
  ->Array.map((row): forecastCue => {
    eventId: row.eventId,
    remainingMs: row.remainingMs,
    durationMs: row.durationMs,
  })
let noDuplicates = (rows: array<TimelineState.upcomingRow>) =>
  equal(rows->Array.map(row => row.occurrenceId)->Set.fromArray->Set.size, rows->Array.length)
let noPlaceholders = (rows: array<TimelineState.upcomingRow>) =>
  equal(rows->Array.some(row => row.eventId->String.includes("/sync-")), false)
let normalSync = (row: Source.sourceRow) =>
  !row.visible && row.signal->Option.isSome && row.jump->Option.isNone
let eventRow = (raid, atMs) => rows(raid)->Array.find((row: Source.sourceRow) => row.atMs == atMs)
let sourceSync = row => Source.sourceSignals(row, 0.0)
let authoredSync = (signal, offset) => {
  let comparable = Source.authoredSignal(signal)
  {...comparable, atMs: Some(comparable.atMs->Option.getOr(0.0) +. offset)}
}
let sourceEvent = (row: Source.sourceRow): Source.comparedRow => {
  name: row.name,
  atMs: row.atMs,
  durationMs: row.durationMs,
  syncs: sourceSync(row),
}
let authoredEvent = (event: TimelineScopes.event, offset): Source.comparedRow => {
  name: event.name,
  atMs: event.atMs +. offset,
  durationMs: event.durationMs,
  syncs: event.syncs->Array.map(sync => authoredSync(sync, offset)),
}
let clock = (id, origin, start, end) => {id, origin, start, end}
let within = (clock, row: Source.sourceRow) => row.atMs >= clock.start && row.atMs <= clock.end
let compareClock = (raid, clock, includeEvent) => {
  let expected =
    rows(raid)
    ->Array.filter(row => row.visible && within(clock, row))
    ->Array.map(row => {
      ...sourceEvent(row),
      atMs: row.atMs -. clock.origin,
      syncs: Source.sourceSignals(row, clock.origin),
    })
  let authored =
    Base.ownedEvents(clock.id, definitions(raid))
    ->Array.filter(includeEvent)
    ->Array.map(event => authoredEvent(event, 0.0))
  equal(authored, expected)
}
let compareHidden = (raid, clock) => {
  let phase = TimelineFixture.phase(raid.timeline, clock.id)
  let expected =
    rows(raid)
    ->Array.filter(row => normalSync(row) && within(clock, row))
    ->Array.flatMap(row => Source.sourceSignals(row, clock.origin))
  equal(phase.syncs->Array.map(sync => authoredSync(sync.signal, 0.0)), expected)
}
let byName = (document, name, rows: array<TimelineState.upcomingRow>) => {
  let definitions = TimelinePlan.byId(document)
  rows
  ->Array.find(row =>
    definitions->Map.get(row.eventId)->Option.mapOr(false, event => event.name == name)
  )
  ->Option.map(row => row.remainingMs)
}
let cueName = (document, cue: TimelineState.cue) =>
  TimelinePlan.byId(document)->Map.get(cue.eventId)->Option.map(event => event.name)
let lastCue = (frame: TimelineState.frame) => frame.cues->Array.get(frame.cues->Array.length - 1)
let compareSource = (raid, keep, offset) =>
  equal(
    definitions(raid)->Array.map(event => authoredEvent(event, offset(event))),
    rows(raid)->Array.filter(keep)->Array.map(sourceEvent),
  )
let visibleWithoutJump = (row: Source.sourceRow) => row.visible && row.jump->Option.isNone
let translatedText = (instance, source, language) =>
  switch ContentRuntime.translateTimeline(
    instance,
    source,
    language->Option.map(language => {ContentRuntime.language: language}),
  ) {
  | Translated(value) => Some(value.text)
  | Missing(_) => None
  }

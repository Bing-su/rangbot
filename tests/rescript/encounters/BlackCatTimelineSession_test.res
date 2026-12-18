module F = DawntrailTimelineFixture
module Driver = EncounterDriver
open F

@module("#src/content/encounters/07-dt/raids/r1n/en.toml?raw") external english: string = "default"
@module("#src/content/encounters/07-dt/raids/r1n/ko.toml?raw") external korean: string = "default"
@get external running: SessionTimelineCues.frame => bool = "running"
@get external clocks: SessionTimelineCues.frame => array<TimelineState.clock> = "clocks"
@send external containsEqual: (Vitest.matcher, 'value) => unit = "toContainEqual"

let raid = load("r1n")
let check = (title, run) => F.check(raid.name, title, run)
let registration = registryEntry(raid.name)
let compiled = TimelineTranslations.resolveTimelineTranslations(
  raid.authored,
  [ContentCatalog.read(english), ContentCatalog.read(korean)],
)
let document = TimelineDocument.read(Compiled(compiled))
let initial = TimelineRuntime.create(document, None, None)
let opening = combat(initial, 0.0)
// Every seam sample is later than this prefix, and stepping does not mutate the input frame.
let beforeSeam = advance(opening, 489_000.0)
let loopHead = "fight/main/loop/cycle/bloody-scratch-2728"
let sourceId = "r1n-timeline"
let startLine = "260|2026-11-06T00:00:00Z|0|1|0|1|0123456789abcdef"
let idleLine = "260|2026-11-06T00:00:00Z|0|0|0|0|0123456789abcdef"
let logRow = (sequence, elapsedMs, line, imported) =>
  {
    "kind": "log",
    "sourceId": sourceId,
    "sequence": sequence,
    "elapsedMs": elapsedMs,
    "line": line,
    "imported": imported,
  }
let log = (sequence, elapsedMs, line) => Driver.wire(logRow(sequence, elapsedMs, line, false))
let zone = {
  "kind": "zoneSnapshot",
  "sourceId": sourceId,
  "sequence": 1,
  "elapsedMs": 0,
  "zoneId": "4C9",
}
let beginning = [Driver.wire(zone), log(2, 0, idleLine), log(3, 0, startLine)]
let encounter = EncounterCompiler.unknown(registration.encounter)
let ordered = inputs => Driver.runEncounter(encounter, inputs, Some(sourceId), None)
let sessionFrame = (current: SessionFrame.t) =>
  current.structured->Option.map(state => state.frame)->Option.getOrThrow
let origin = (clocks: array<TimelineState.clock>, filter) =>
  clocks->Array.find(clock => filter(clock.id))->Option.map(clock => clock.originMs)
let primaryOrigin = clocks => origin(clocks, id => id != "fight")
let bloodyScratch = (frame, atMs) => cast(frame, atMs, "Black Cat", "9340")
let scratchLog = name =>
  "[12:00:00.000] StartsCasting 14:40000001:" ++ name ++ ":9340:Action:E0000000::4.70:0:0:0:0"

check("validates the current parser profile and territory", () => {
  equal(TimelineInput.inspect(document).diagnostics, [])
  equal(registration.zoneIds, ["4C9"])
})
check("preserves disabled syncs, duration bars and bilingual labels independently", () => {
  let definitions = TimelinePlan.definitions(document)
  let instance = ContentRuntime.createContentI18n("en", registration.catalogs)
  let find = id => definitions->Array.find(event => event.id == id)
  equal(
    find("fight/main/leaping-one-two-paw-jump-2416")->Option.map(event => event.syncs),
    Some([]),
  )
  equal(
    find("fight/main/mouser-telegraphs-886")->Option.map(event => event.durationMs),
    Some(8700.0),
  )
  equal(find("fight/main/sync-89"), None)
  let phase =
    document->TimelinePlan.scopeDocument->TimelineScopes.phases->Array.get(0)->Option.getOrThrow
  equal(phase.syncs->Array.some(sync => sync.signal.atMs == Some(8900.0)), true)
  equal(translatedText(instance, "Bloody Scratch", Some("ko")), Some("피묻은 손톱자국"))
  ContentCatalog.read(korean).names
  ->Vitest.expect
  ->Vitest.matches({"Black Cat": "블랙 캣", "Copy Cat": "카피 캣"})
})

check(
  "previews the first loop head thirty seconds ahead with the eventual occurrence identity",
  () => {
    let before = advance(opening, 242_800.0)
    let active = advance(before, 270_200.0)
    let head = frame =>
      TimelineRuntime.upcoming(frame, 100.0)->Array.find(row => row.eventId == loopHead)
    equal(head(before)->Option.map(row => row.remainingMs), Some(30_000.0))
    equal(
      head(before)->Option.map(row => row.occurrenceId),
      head(active)->Option.map(row => row.occurrenceId),
    )
    equal(head(active)->Option.map(row => row.remainingMs), Some(2600.0))
  },
)
[(500.25, 500.25), (1000.0, 0.0), (120_000.0, 0.0)]->Array.forEach(((atMs, originMs)) =>
  check(
    "uses repeated initial signals for sync without restarting the pull at " ++
    Float.toString(atMs),
    () => {
      let repeated = combat(opening, atMs)
      equal(primaryOrigin(repeated.clocks), Some(originMs))
      equal(repeated.generation, opening.generation)
      equal(repeated.cancelledScopes, [])
    },
  )
)
check("selects the earliest-ending overlapping source sync window", () => {
  let frame = opening->ability(29_000.0, "Black Cat", "930A")
  equal(frame.diagnostics, [])
  equal(primaryOrigin(frame.clocks), Some(1200.0))
})
check("predicts the opening and two later loop heads without duplicate boundary rows", () => {
  let frame = advance(opening, 711_600.0)
  let heads = frame.cues->Array.filter(cue => cue.eventId == loopHead)
  equal(heads->Array.map(cue => cue.dueMs), [272_800.0, 492_200.0, 711_600.0])
  equal(heads->Array.map(cue => cue.occurrenceId)->Set.fromArray->Set.size, 3)
  let first = frame.cues->Array.find(cue => cue.eventId == "fight/main/bloody-scratch-136")
  equal(first->Option.map(cue => cue.dueMs), Some(13_600.0))
  equal(frame.cues->Array.some(cue => cue.eventId == "bloody-scratch-4922"), false)
  equal(frame.diagnostics, [])
})
[
  (489_700.0, 499_800.0),
  (494_699.75, 504_799.75),
  (494_700.0, 502_300.0),
  (489_600.0, 502_300.0),
  (494_800.0, 502_300.0),
]->Array.forEach(((atMs, middleMs)) =>
  check("resynchronizes across the loop seam at " ++ Float.toString(atMs), () => {
    let corrected = beforeSeam->ability(atMs, "Black Cat", "9340")
    let next = advance(corrected, 510_000.0)
    let middle = next.cues->Array.find(cue => cue.eventId == "fight/main/loop/cycle/middle-2829")
    equal(middle->Option.map(cue => cue.dueMs), Some(middleMs))
    equal(corrected.diagnostics, [])
    equal(next.diagnostics, [])
  })
)
[("Black Cat", 100.0), ("블랙 캣", 100.0), ("Unrelated", 0.0)]->Array.forEach(((
  source,
  expected,
)) =>
  check("matches cast sources independently of display language: " ++ source, () => {
    let frame = cast(opening, 9000.0, source, "9340")
    equal(primaryOrigin(frame.clocks), Some(expected))
    equal(frame.diagnostics, [])
  })
)

["initial", "restored"]->Array.forEach(kind =>
  check("does not treat a " ++ kind ++ " in-combat snapshot as a new pull", () => {
    let run = ordered(kind == "initial" ? [Driver.wire(zone)] : beginning)
    if kind == "restored" {
      run.next(Driver.wire({"kind": "sourceLost", "elapsedMs": 1000}))->ignore
      run.log(1100.0, "Territory 01:4C9:AAC Light-heavyweight M1")->ignore
    }
    run.log(2000.0, startLine)->ignore
    run.log(2500.0, startLine)->ignore
    equal(run.session->sessionFrame->running, false)
    equal(run.upcoming(), [])
    run.log(
      3000.0,
      "StartsCasting 14:40000001:Black Cat:9309:Action:E0000000::4.70:0:0:0:0",
    )->ignore
    run.session.alerts
    ->Vitest.expect
    ->Vitest.matches([{"messageKey": "global.leftThenRight", "dueMs": 3000}])
    equal(run.session->sessionFrame->running, false)
    run.log(4000.0, idleLine)->ignore
    run.log(5000.0, startLine)->ignore
    equal(run.session->sessionFrame->running, true)
    run.upcoming()
    ->Vitest.expect
    ->containsEqual({"id": "fight/main/bloody-scratch-136", "remainingMs": 13600})
    equal(run.failures, [])
  })
)
check("resolves overlapping source windows through the ordinary session", () => {
  let fields = CombatInputFixture.example()->String.split("|")
  fields->Array.setUnsafe(3, "Black Cat")
  fields->Array.setUnsafe(4, "930A")
  let run = ordered(beginning->Array.concat([log(4, 29_000, fields->Array.join("|"))]))
  equal(run.session->sessionFrame->clocks->primaryOrigin, Some(1200.0))
})
["Black Cat", "블랙 캣"]->Array.forEach(boss =>
  check("starts and syncs parsed logs from " ++ boss, () => {
    let run = ordered(beginning->Array.concat([log(4, 9000, scratchLog(boss))]))
    equal(run.session->sessionFrame->running, true)
    equal(run.session->sessionFrame->clocks->primaryOrigin, Some(100.0))
    run.session.alerts->Vitest.expect->Vitest.matches([{"messageKey": "global.aoe"}])
  })
)
check("does not infer a start from a cast or an imported combat record", () => {
  let noStart = ordered([Driver.wire(zone), log(2, 9000, scratchLog("Black Cat"))])
  let imported = Replay.runOrdered(
    encounter,
    sourceId,
    [Replay.raw(zone), Replay.raw(logRow(2, 0, startLine, true))],
    None,
  )
  equal(noStart.session->sessionFrame->running, false)
  equal(imported.current.session->sessionFrame->running, false)
  equal(
    imported.frames->Array.get(1)->Option.map(frame => frame.outcome),
    Some(InputAdapter.SkippedImport),
  )
})
check("wipes, stays idle and starts a fresh pull through the same parser and session", () => {
  let run = ordered(
    beginning->Array.concat([
      log(4, 10_000, "[17:23:28.678] Director 21:80034E6C:4000000F:B5D:00:00:00"),
      Driver.wire({"kind": "tick", "sourceId": sourceId, "sequence": 5, "elapsedMs": 20_000}),
      log(6, 20_500, idleLine),
      log(7, 21_000, startLine),
    ]),
  )
  equal(run.frames->Array.get(3)->Option.map(frame => frame->sessionFrame->running), Some(false))
  equal(run.frames->Array.get(4)->Option.map(frame => frame->sessionFrame->running), Some(false))
  equal(run.session->sessionFrame->running, true)
  equal(origin(run.session->sessionFrame->clocks, id => id == "fight"), Some(21_000.0))
})
["sourceLost", "reset"]->Array.forEach(kind =>
  check("clears the timeline on " ++ kind, () => {
    let input = Driver.wire({"kind": kind, "sourceId": sourceId, "sequence": 4, "elapsedMs": 1000})
    equal(ordered(beginning->Array.concat([input])).session->sessionFrame->running, false)
  })
)
check("clears the timeline when an actual territory record leaves the encounter", () => {
  let input = log(4, 1000, "[12:00:00.000] Territory 01:123:Other")
  equal(ordered(beginning->Array.concat([input])).session->sessionFrame->running, false)
})

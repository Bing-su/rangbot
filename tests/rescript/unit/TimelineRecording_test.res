open TimelineScenario
module Codec = TimelineRecordingCodec
module Input = CombatInputFixture
module Driver = EncounterDriver
module Frame = TimelineFixture

@module("$project/tests/fixtures/timeline-contract/phase-control.json")
external phaseControl: Codec.input = "default"
@module("$project/tests/fixtures/timeline-contract/phase-control.kdl?raw")
external phaseControlKdl: string = "default"
@module("$project/tests/fixtures/timeline-contract/ability-deadline.json")
external boundary: Codec.input = "default"
@module("$project/tests/fixtures/timeline-contract/ability-deadline.kdl?raw")
external boundaryKdl: string = "default"
@module("$project/tests/fixtures/timeline-contract/parent-sync-deadline.json")
external parentSync: Codec.recording = "default"
@module("$project/tests/fixtures/timeline-contract/parent-sync-deadline.kdl?raw")
external parentSyncKdl: string = "default"

external raw: Codec.recording => Codec.input = "%identity"
let replay = (source, input) => TimelineRecording.replayTimelineRecording(read(source), input, None)
let stage = (source, input, cutoff) => TimelineInspection.replay(Text(source), input, cutoff)
let observed = (kind, atMs, fields): Codec.observation => {kind, atMs, fields}
let cast = (atMs, id) => observed("Ability", atMs, dict{"id": id})
let pull = atMs => observed("Pull", atMs, Dict.make())
let record = (endMs, observations): Codec.recording => {version: 1, endMs, observations}
let eventTimes = (result: TimelineRecording.replay) =>
  result.events->Array.map(event => (event.eventId, event.atMs))
let driver = (source, id) => {
  let encounter = EncounterCompiler.unknown({"zoneId": "326", "timeline": source})
  let run = Driver.create({encounter: encounter}, id, None, None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, "326")))->ignore
  run
}
let act = (run: Driver.driver, atMs, id) => {
  let caster: Input.actor = {id: "400000AB", name: "Boss"}
  run.log(atMs, Input.action(id, caster, None))->ignore
}

Vitest.verify("replays portable observations without inventing a start or an ACT actor ID", () => {
  let result = replay(phaseControlKdl, phaseControl)
  equal(
    result.events->Array.map(event => event.eventId),
    ["first/main/first-hit", "second/main/second-zero", "root", "second/main/second-hit"],
  )
  equal(result.frame.running, false)
  equal(result.diagnostics, [])
})
[("reordered", [pull(2.0), pull(1.0)]), ("out of range", [pull(11.0)])]->Array.forEach(((
  label,
  observations,
)) =>
  Vitest.verify("rejects " ++ label ++ " observations", () =>
    rejects(
      () => ZodSchema.parse(Codec.recordingSchema, record(10.0, observations)),
      Message("Observations must remain ordered"),
    )
  )
)
Vitest.verify("preserves provenance as metadata", () => {
  let parsed = ZodSchema.parse(
    Codec.recordingSchema,
    record(0.0, [{...pull(0.0), sourceEventIndex: 42.0}]),
  )
  let observation = parsed.observations->Array.get(0)->Option.getOrThrow
  equal(observation.sourceEventIndex, Some(42.0))
  equal(observation.fields, Dict.make())
})
Vitest.verify("attributes a sync diagnostic to its own observation within a timestamp", () => {
  let source = `timeline 2 "Sync provenance" {
    start Pull
    sync 3 Advance
    event crossed 2 name=Crossed
  }`
  let result = replay(
    source,
    raw(
      record(
        1500.0,
        [
          pull(0.0),
          {...observed("Advance", 1500.0, Dict.make()), sourceEventIndex: 42.0},
          {...observed("Checkpoint", 1500.0, Dict.make()), sourceEventIndex: 43.0},
        ],
      ),
    ),
  )
  partial(result.diagnostics, [{"kind": "skipped", "sourceEventIndex": 42}])
  equal(result.events, [])
})
[("A[1]", false), ("A(1)", false), ("A(1)", true)]->Array.forEach(((pattern, futureSync)) =>
  Vitest.verify(
    "settles a phase deadline independently of Ability filter eligibility (" ++
    pattern ++
    " " ++
    Bool.toString(futureSync) ++ ")",
    () => {
      let authored = boundaryKdl->String.replace(`regex id "A(1)"`, `regex id "${pattern}"`)
      let timeline = futureSync ? authored : authored->String.replace("sync 1 Ability id=A2", "")
      let run = driver(timeline, "unrelated-ability")
      act(run, 0.0, "A1")
      act(run, 2000.0, "A2")
      equal(Frame.requireSessionFrame(run.session).phaseId, Some("one/next"))
      let result = replay(timeline, boundary)
      equal(result.frame.phaseId, Some("one/next"))
      equal(eventTimes(result), [("one/next/next-hit", 3000.0)])
      equal(result.diagnostics, [])
      let inspected = stage(timeline, boundary, 3000.0)
      equal(inspected.frame.phaseId, Some("one/next"))
      equal(
        inspected.trace
        ->Array.get(1)
        ->Option.flatMap(observation => observation.fields->Dict.get("id")),
        Some("A2"),
      )
    },
  )
)
Vitest.verify("preserves a case-sensitive Ability identifier in a portable recording", () => {
  let source = `timeline 2 "Portable Ability" {
    start Ability { regex id "a[1]"; }
    event hit 1 name=Hit
  }`
  let result = replay(source, raw(record(1000.0, [cast(0.0, "a1")])))
  equal(eventTimes(result), [("hit", 1000.0)])
})
Vitest.verify("projects and enters a phase at the deadline corrected by its parent sync", () => {
  let run = driver(parentSyncKdl, "parent-sync")
  parentSync.observations->Array.forEach(observation =>
    act(run, observation.atMs, observation.fields->Dict.get("id")->Option.getOrThrow)
  )
  equal(Frame.requireSessionFrame(run.session).phaseId, Some("one/opening"))
  equal(Frame.requireSessionFrame(run.tick(2199.0)).phaseId, Some("one/opening"))
  equal(Frame.requireSessionFrame(run.tick(2200.0)).phaseId, Some("one/next"))
  let inspected = stage(parentSyncKdl, raw(parentSync), 2000.0)
  equal(inspected.frame.phaseId, Some("one/opening"))
  equal(project(inspected.frame, 1000.0, 10).rows->projection, [("one/next/next", 200.0)])
  equal(inspected.frame.phaseId, Some("one/opening"))
  let result = replay(parentSyncKdl, raw(parentSync))
  equal(
    result.phases->Array.map(phase => (phase.phaseId, phase.atMs)),
    [(Some("one/opening"), 0.0), (Some("one/next"), 2200.0)],
  )
  equal(eventTimes(result), [("one/next/next", 2200.0)])
  equal(result.diagnostics, [])
})

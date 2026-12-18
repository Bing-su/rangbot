module Check = LogTest.Check
module Fixture = WireEncounterFixture
@module("$project/tests/fixtures/ordered-input.json")
external wireFixture: array<unknown> = "default"
@module("$project/tests/fixtures/synthetic-example/replay.toml?raw")
external fixture: string = "default"
@module("smol-toml") external parse: string => unknown = "parse"
@module("fast-check") external record: 'fields => Check.generator<'value> = "record"
@val external copy: 'value => 'value = "structuredClone"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
let verify = (name, test) => Vitest.verify("encounter replay " ++ name, test)
let equal = LogTest.equal
let strict = (actual, expected) => Vitest.expect(actual)->LogTest.strictlyEqual(expected)
let at = EncounterScenario.at
let opening = "[12:00:00.000] Territory 01:86:Zone"
let probe = "[12:00:00.000] ChatLog 00:0038::rangbot probe"
let encounter = Replay.raw({
  "timeline": "timeline 2 \"Language probe\" {}",
  "zoneId": "86",
  "encounterLogRules": [
    {
      "id": "language",
      "scope": "encounter",
      "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": "rangbot probe"}},
      "alert": {"messageKey": "language"},
      "resolve": context => {"language": context["context"]["logLanguage"]},
    },
  ],
})
type kind = {kind: string, line?: string}
type event = {...kind, elapsedMs: float, sequence: float}
type step = {advanceMs: float, input: kind}
type recording = {events: array<unknown>}
external eventFields: unknown => event = "%identity"
let event = (kind, line, sequence, elapsedMs) =>
  switch line {
  | Some(line) =>
    Replay.raw({"kind": kind, "line": line, "sequence": sequence, "elapsedMs": elapsedMs})
  | None => Replay.raw({"kind": kind, "sequence": sequence, "elapsedMs": elapsedMs})
  }
let initial = [event("log", Some(opening), 1.0, 0.0), event("log", Some(probe), 2.0, 1.0)]
let ordered = events =>
  events->Array.map(raw => {
    let fields = eventFields(raw)
    let {kind, sequence, elapsedMs} = fields
    switch fields.line {
    | Some(line) =>
      Replay.raw({
        "kind": kind,
        "line": line,
        "elapsedMs": elapsedMs,
        "sequence": sequence,
        "sourceId": "source",
        "imported": false,
      })
    | None =>
      Replay.raw({
        "kind": kind,
        "elapsedMs": elapsedMs,
        "sequence": sequence,
        "sourceId": "source",
      })
    }
  })
let generatedInputs = {
  let input: Check.generator<kind> = Check.constants([
    {kind: "tick"},
    {kind: "reset"},
    {kind: "sourceLost"},
    {kind: "log", line: opening},
    {kind: "log", line: probe},
  ])
  let step: Check.generator<step> = record({
    "advanceMs": Check.integer({"min": 0.0, "max": 6000.0}),
    "input": input,
  })
  Check.array(step, {"maxLength": 12})->Check.map(steps => {
    // Start with an observable alert so short reset or loss sequences exercise retained state.
    let elapsedMs = ref(1.0)
    let events = steps->Array.mapWithIndex((step, index) => {
      elapsedMs := elapsedMs.contents +. step.advanceMs
      event(step.input.kind, step.input.line, Int.toFloat(index + 3), elapsedMs.contents)
    })
    initial->Array.concat(events)
  })
}
let run = events => Replay.run(encounter, Replay.raw(events), None)
let fixtureEncounter = Replay.raw(Fixture.example)

verify(
  "matches ordered replay for generated event/time/reset sequences without modifying inputs",
  () => {
    Check.verify(
      Check.property(generatedInputs, events => {
        let original = copy(events)
        let plain = run(events)
        let ordered = Replay.runOrdered(encounter, "source", ordered(events), None)
        strict(ordered.frames->Array.map(frame => frame.state.session), plain.frames)
        strict(ordered.current.session, plain.current)
        equal(ordered.frames->Array.every(frame => frame.outcome == InputAdapter.Processed), true)
        strict(run(events), plain)
        strict(events, original)
      }),
      {"numRuns": 100},
    )
  },
)

verify("retains each generated replay frame after subsequent inputs", () => {
  Check.verify(
    Check.property(generatedInputs, events => {
      let result = run(events)
      // Replay prefixes to check nested state and Maps without serializing them away.
      result.frames->Array.forEachWithIndex(
        (frame, index) => strict(frame, run(events->Array.slice(~end=index + 1)).current),
      )
    }),
    {"numRuns": 50},
  )
})

verify("replays language-sensitive triggers with the selected log language", () => {
  let context: ReplayRecording.context = {logLanguage: "ko"}
  let plain = Replay.run(encounter, Replay.raw(initial), Some(context))
  let ordered = Replay.runOrdered(encounter, "source", ordered(initial), Some(context))
  let values = (state: SessionFrame.t) =>
    state.alerts->Array.get(0)->Option.flatMap(alert => alert.values)
  equal(values(plain.current), Some({"language": "ko"}))
  equal(values(ordered.current.session), Some({"language": "ko"}))
  Vitest.expect(() => Replay.run(encounter, Replay.raw(initial), Some({logLanguage: ""})))->throws(
    "Too small: expected string to have >=1 characters",
  )
})

verify("changes session context without changing its previous state", () => {
  let previous = CombatSession.create(encounter, None)
  let updated = CombatSession.setContext(previous, {"logLanguage": "ko"})
  equal(previous.context.logLanguage, "unknown")
  equal(updated.context.logLanguage, "ko")
  equal(LogTest.frozen(updated.context), true)
  equal(LogTest.frozen(updated.context.options), true)
  Vitest.expect(() =>
    CombatSession.setContext(
      previous,
      {
        "logLanguage": "en",
        "options": dict{"example": "a"->String.repeat(257)},
      },
    )
  )->throws("Too big: expected string to have <=256 characters")
  Vitest.expect(() => CombatSession.setContext(previous, {"logLanguage": ""}))->throws(
    "Too small: expected string to have >=1 characters",
  )
})

verify("replays the shared host protocol through the ordered adapter", () => {
  let first = Replay.runOrdered(fixtureEncounter, "act-1", wireFixture, None)
  let second = Replay.runOrdered(fixtureEncounter, "act-1", wireFixture, None)
  strict(first, second)
  equal(at(first.frames, 0).state.session.zoneId, Some("123"))
  equal(at(first.frames, 2).state.session.zoneId, None)
  equal(at(first.frames, 2).outcome, InputAdapter.Processed)
})

verify("reports discontinuities during ordered replay", () => {
  let result = Replay.runOrdered(
    fixtureEncounter,
    "act-1",
    [at(wireFixture, 0), at(wireFixture, 2)],
    None,
  )
  equal(at(result.frames, 1).outcome, InputAdapter.Discontinuity)
  equal(result.current.session.zoneId, None)
})

verify("reproduces timeline, delayed alert, and source-loss reset", () => {
  let schema: ZodSchema.t<recording> = ZodSchema.strict({
    "events": ZodSchema.unknown()->ZodSchema.array,
  })
  let {events} = ZodSchema.parse(schema, parse(fixture))
  let first = Replay.run(fixtureEncounter, Replay.raw(events), None)
  let second = Replay.run(fixtureEncounter, Replay.raw(events), None)
  strict(first, second)
  let cast = at(first.frames, 1)
  let due = at(first.frames, 2)
  strict(
    CombatSession.upcoming(cast, Some(3.0))->Array.get(0),
    Some({"id": "incoming", "remainingMs": 10000.0}),
  )
  strict(
    due.alerts,
    [
      {
        "scope": "encounter",
        "dueMs": 1000.0,
        "instruction": Fixture.movement.alert.instruction,
        "messageKey": "move",
      },
    ],
  )
  strict(CombatSession.upcoming(first.current, Some(3.0)), [])
  equal(first.current.zoneId, None)
})

verify("rejects invalid, malformed, and out-of-order replay input", () => {
  let run = events => Replay.run(fixtureEncounter, Replay.raw(events), None)
  Vitest.expect(() => run(dict{}))->throws("Invalid input: expected array, received object")
  Vitest.expect(() => run([CombatInputFixture.log(1.0, 0.0, "StartsCasting 14:missing")]))->throws(
    "Invalid supported ACT log line",
  )
  Vitest.expect(() =>
    run([CombatInputFixture.tick(1.0, 1.0), CombatInputFixture.tick(2.0, 0.0)])
  )->throwsPattern(/out of order/)
})

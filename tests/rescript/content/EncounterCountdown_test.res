open EncounterTimelineScenario
module F = LightHeavyweightFixture

let catalogs: ContentCatalog.sources = {
  en: "[messages]\nwarning=\"Move\"",
  ko: "[messages]\nwarning=\"이동\"",
}
let timeline = `timeline 2 "Countdown" {
  start GameLog code="0038" line="start"
  wipe GameLog code="0038" line="wipe"
  phase fight {
    step main {
      enter GameLog code="0038" line="start"
      event hit 2 name="Hit"
    }
  }
}`

// These fixtures exercise the full authored wire shape at the compiler boundary.
external authoredDefinition: 'fixture => EncounterCompiler.definition = "%identity"
@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"
@val external nan: float = "NaN"
@val external infinity: float = "Infinity"
let countdownOptions: Callouts.options = {durationMs: 8000.0, countdownMs: 5100.0}
let chatMatch = text => {"code": "0038", "text": text}

let entry = EncounterCompiler.compileEncounter(
  authoredDefinition({
    "id": "countdown-test",
    "zoneId": "123",
    "resetOn": [{"eventKind": "gameLog", "match": chatMatch("wipe")}],
    "triggers": [
      Replay.raw({
        "id": "static",
        "eventKind": "gameLog",
        "match": chatMatch("static"),
        "delayMs": 1000.0,
        "alert": Callouts.build("warning", Some(countdownOptions)),
      }),
      Replay.raw({
        "id": "decision",
        "eventKind": "gameLog",
        "match": chatMatch("decision"),
        "delayMs": 1000.0,
        "postRun": _ => {"alerts": [Callouts.build("warning", Some(countdownOptions))]},
      }),
      Replay.raw({
        "id": "response",
        "eventKind": "gameLog",
        "match": chatMatch("response"),
        "delayMs": 1000.0,
        "response": Responses.responses.bigAoe(Some(countdownOptions)),
      }),
      Replay.raw({
        "id": "cue",
        "on": {"kind": "timelineCue", "eventId": "fight/main/hit"},
        "alert": {"messageKey": "warning", "durationMs": 8000.0, "countdownMs": 5100.0},
      }),
      Replay.raw({
        "id": "keyed",
        "eventKind": "gameLog",
        "match": chatMatch("keyed"),
        "postRun": _ =>
          {"alerts": [Callouts.build("warning", Some({...countdownOptions, id: "timer"}))]},
      }),
    ],
  }),
  Some(timeline),
  catalogs,
)
let zone = F.zone(1.0, "123")
let chat = (sequence, atMs, text) => F.log(sequence, atMs, "ChatLog 00:0038::" ++ text)
let replay = (entry: EncounterCompiler.registration, inputs) =>
  Driver.runEncounter(EncounterCompiler.unknown(entry.encounter), inputs, None, None)

["static", "decision", "response"]->Array.forEach(kind =>
  Vitest.verify(`retains the ${kind} alert's logical due time on sparse delivery`, () => {
    let run = replay(entry, [zone, chat(2.0, 1000.0, kind), F.tick(3.0, 5000.0)])
    partial(run.session.alerts, [{"dueMs": 2000.0, "durationMs": 8000.0, "countdownMs": 5100.0}])
    equal(run.session.contentFailures, [])
  })
)

Vitest.verify("keeps timeline countdown timing and cancels pending countdowns on wipe", () => {
  let run = replay(entry, [zone, chat(2.0, 1000.0, "start"), F.tick(3.0, 5000.0)])
  partial(run.session.alerts, [{"dueMs": 3000.0, "countdownMs": 5100.0}])
  let wiped = replay(
    entry,
    [
      zone,
      chat(2.0, 1000.0, "start"),
      chat(3.0, 1500.0, "static"),
      chat(4.0, 2000.0, "wipe"),
      F.tick(5.0, 5000.0),
    ],
  )
  equal(wiped.session.alerts, [])
})

Vitest.verify("replaces an owned countdown silently and removes it with its encounter", () => {
  let run = replay(
    entry,
    [zone, chat(2.0, 1000.0, "keyed"), chat(3.0, 3000.0, "keyed"), chat(4.0, 4000.0, "wipe")],
  )
  let display = (active, index) =>
    AlertPresentation.presentAlerts(active, at(run.frames, index).alertChanges->presentationChange)
  let first = display([], 1)
  let revised = display(first.visible, 2)
  partial(first.visible, [{"dueMs": 1000.0, "countdownMs": 5100.0, "speechKey": "warning"}])
  partial(revised.visible, [{"dueMs": 3000.0, "countdownMs": 5100.0}])
  equal(revised.announce, [])
  equal(display(revised.visible, 3).visible, [])
})

[0.0, -1.0, 1.5, nan, infinity]->Array.forEach(countdownMs =>
  Vitest.verify(`rejects invalid external countdown ${Driver.text(countdownMs)}`, () => {
    let result = ZodSchema.safeParse(
      SessionCodecs.postRunSchema,
      {"alerts": [{"messageKey": "warning", "countdownMs": countdownMs}]},
    )
    equal(result.data, None)
  })
)

Vitest.verify("rejects an overflowing countdown deadline", () => {
  Vitest.expect(() =>
    SessionInitialize.createAlert(9007199254740991.0, "warning", {countdownMs: 1.0}, None)
  )->errorMatches("Alert countdown deadline is outside the safe integer range")
})

[(0.0, [3000.0, 4000.0, 13000.0, 16100.0]), (10000.0, [3000.0, 13000.0, 16100.0])]->Array.forEach(((
  suppressMs,
  dueTimes,
)) =>
  Vitest.verify(
    `applies ${Driver.text(suppressMs)} ms cue suppression across events and resets on wipe`,
    () => {
      let multipleHits =
        timeline->String.replace(
          "event hit 2 name=\"Hit\"",
          [
            "event hit 2 name=\"Hit\"",
            "event second 3 name=\"Second\"",
            "event later 12 name=\"Later\"",
          ]->Array.join("\n"),
        )
      let grouped = EncounterCompiler.compileEncounter(
        {
          id: "cue-suppression",
          zoneId: One("123"),
          triggers: [
            {
              id: "hit-group",
              on: {
                eventId: Many(["fight/main/hit", "fight/main/second", "fight/main/later"]),
                suppressMs,
              },
              alert: {messageKey: "warning", speechKey: "warning"},
            },
          ],
        },
        Some(multipleHits),
        catalogs,
      )
      let run = replay(
        grouped,
        [
          zone,
          chat(2.0, 1000.0, "start"),
          F.tick(3.0, 13000.0),
          chat(4.0, 14000.0, "wipe"),
          chat(5.0, 14100.0, "start"),
          F.tick(6.0, 16100.0),
        ],
      )
      equal(run.alerts->Array.map(alert => alert.SessionFrame.dueMs), dueTimes)
    },
  )
)

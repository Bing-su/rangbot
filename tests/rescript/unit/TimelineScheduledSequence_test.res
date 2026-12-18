open TimelineScenario

@module("$project/tests/fixtures/timeline-contract/scheduled-sequence.json")
external recording: TimelineRecordingCodec.input = "default"
@module("$project/tests/fixtures/timeline-contract/scheduled-sequence.kdl?raw")
external source: string = "default"

let firstPhase = document =>
  document->TimelinePlan.scopeDocument->TimelineScopes.phases->Array.get(0)->Option.getOrThrow

Vitest.verify("expands scheduled sequences without an observation-dependent clock", () => {
  let document = read(source)
  let phase = firstPhase(document)
  equal(phase.sequences, [])
  equal(phase.syncs->Array.get(0)->Option.flatMap(sync => sync.signal.atMs), Some(5000.0))
  let result = TimelineRecording.replayTimelineRecording(document, recording, None)
  equal(
    result.events->Array.map(event => (event.eventId, event.atMs)),
    [
      ("main/main/scheduled-hit", 7500.0),
      ("main/main/choice/left/left-hit", 9000.0),
      ("main/main/loop/pulses/pulse", 10500.0),
      ("main/main/loop/pulses/pulse", 12500.0),
      ("main/main/parent-hit", 14500.0),
    ],
  )
})
[
  `section "x" at=1 { on "Pull"; event "hit" 0 name="Hit"; }`,
  `section "x" at=1 {}`,
  `section "x" at=1 { event "hit" 0 name="Hit"; }; section "x" at=2 { event "hit" 1 name="Other"; }`,
]->Array.forEach(body =>
  Vitest.verify("rejects conflicting scheduled declarations: " ++ body, () =>
    rejects(
      () =>
        read(
          `timeline 2 "Invalid" {
      phase main { step main { enter "Pull"; ${body}; }; }
    }`,
        ),
      Pattern(/Unsupported section|requires a body|Duplicate event/),
    )
  )
)
Vitest.verify("defaults only event-owned syncs and keeps explicit overrides", () => {
  let document = read(`timeline 2 "Defaults" {
    phase main {
        step main {
            enter "Pull"
            section "group" at=5 {
                event hit 2 name="Hit" {
                    sync "Ability" id="A"
                    sync 3 "Other"
                }
            }
        }
    }
}`)
  let event = firstPhase(document).events->Array.get(0)->Option.getOrThrow
  equal(event.syncs->Array.map(sync => sync.atMs), [Some(7000.0), Some(8000.0)])
  rejects(() =>
    read(`timeline 2 "Invalid" {
    phase main {
        step main {
            enter "Pull"
            sync "Ability"
        }
    }
}`)
  , Pattern(/Too small/))
})

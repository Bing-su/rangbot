open TimelineScenario
module Codec = TimelineRecordingCodec

@module("$project/tests/fixtures/timeline-contract/phase-control.json")
external phaseControl: Codec.recording = "default"
@module("$project/tests/fixtures/timeline-contract/phase-control.kdl?raw")
external phaseControlKdl: string = "default"
@module("$project/tests/fixtures/timeline-contract/choice-clock.json")
external choice: Codec.input = "default"
@module("$project/tests/fixtures/timeline-contract/choice-clock.kdl?raw")
external choiceKdl: string = "default"
@module("$project/tests/fixtures/timeline-contract/forecast-rewind.json")
external rewind: Codec.input = "default"
@module("$project/tests/fixtures/timeline-contract/forecast-rewind.kdl?raw")
external rewindKdl: string = "default"
@module("$project/tests/fixtures/timeline-contract/transition-deadline.json")
external deadline: Codec.input = "default"
@module("$project/tests/fixtures/timeline-contract/transition-deadline.kdl?raw")
external deadlineKdl: string = "default"

let eventTimes = (result: TimelineRecording.replay) =>
  result.events->Array.map(event => (event.eventId, event.atMs))
let replay = TimelineRecording.replayTimelineRecording
Vitest.verify(
  "keeps the shared timed-entry, late sync, source-list and cancellation contract",
  () => {
    let events = []
    let frame = phaseControl.observations->Array.reduce(phaseControlKdl->read->initial, (
      frame,
      observation,
    ) => {
      let frame = input(
        frame,
        observation.atMs,
        [{kind: observation.kind, fields: observation.fields}],
      )
      frame.cues->Array.forEach(cue => events->Array.push((cue.eventId, cue.eventDueMs))->ignore)
      frame
    })
    equal(
      events,
      [
        ("first/main/first-hit", 2000.0),
        ("second/main/second-zero", 5000.0),
        ("root", 7000.0),
        ("second/main/second-hit", 8500.0),
      ],
    )
    equal(frame.running, false)
    equal(frame.scopes, [])
  },
)
Vitest.verify("forecasts a choice while its window is open at the parent join boundary", () => {
  let document = read(choiceKdl)
  let frame = replay(document, choice, Some(7100.0)).frame
  let alternatives = project(frame, 3000.0, 10).alternatives
  let late = alternatives->Array.find(option => option.optionId == "fight/opening/route/late")
  partial(
    late,
    {
      "choiceAtMs": 5000,
      "atMs": 7500,
      "state": "open",
      "rows": [{"eventId": "fight/opening/route/late/hit", "remainingMs": 1400}],
    },
  )
  equal(replay(document, choice, Some(7200.0)).frame.phaseId, Some("fight/opening/route/late"))
})
Vitest.verify("restores past displays and preserves choice expiry across clock correction", () => {
  let document = read(rewindKdl)
  let at = atMs => replay(document, rewind, Some(atMs)).frame
  equal(project(at(2000.0), 8000.0, 10).rows->projection, [("fight/opening/displayed", 1000.0)])
  let waiting = project(at(3600.0), 8000.0, 10).alternatives
  equal(
    waiting->Array.map(option => option.state),
    [
      TimelineUpcoming.WaitingOption,
      TimelineUpcoming.UnresolvedOption,
      TimelineUpcoming.WaitingOption,
    ],
  )
  equal(at(4050.0).phaseId, Some("fight/opening"))
  equal(at(4100.0).phaseId, Some("fight/opening/route/early"))
  equal(
    replay(document, rewind, None)->eventTimes,
    [
      ("fight/opening/displayed", 1000.0),
      ("fight/opening/route/early/hit", 4100.0),
      ("fight/opening/displayed", 6500.0),
      ("fight/opening/route/early/hit", 7500.0),
    ],
  )
})
Vitest.verify(
  "uses authored order before enforcing the row limit and defers equal-time replay work",
  () => {
    let document = read(deadlineKdl)
    let frame = replay(document, deadline, Some(0.0)).frame
    partial(project(frame, 3000.0, 1).rows, [{"eventId": "fight/incoming/hit"}])
    equal(replay(document, deadline, None)->eventTimes, [("fight/incoming/hit", 2000.0)])
    let inspected = TimelineInspection.replay(Text(deadlineKdl), deadline, 5000.0)
    equal(
      inspected.trace
      ->Array.slice(~start=-2)
      ->Array.map(trace => (trace.phase, trace.sourceEventIndex)),
      [(Some("fight/outgoing"), Some(40.0)), (None, Some(41.0))],
    )
  },
)

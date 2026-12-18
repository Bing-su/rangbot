open TimelineScenario
module Codec = TimelineRecordingCodec

@module("$project/tests/fixtures/timeline-contract/flow-sequence.json")
external observations: Codec.recording = "default"
@module("$project/tests/fixtures/timeline-contract/flow-sequence.kdl?raw")
external source: string = "default"
external raw: Codec.recording => Codec.input = "%identity"

Vitest.verify("links original option declarations without synthetic preview definitions", () => {
  let model = TimelineInspection.inspect(Text(source))
  let row =
    model.rows->Array.find(row => row.id == "fight/opening/choice/left/left-hit")->Option.getOrThrow
  partial(row.authored, {"relativeMs": 1000, "path": "fight / opening / choice / left"})
  equal(row.authored.line > 0, true)
  equal(row.exits, [{"target": "fight/continuation", "atMs": 3000}])
})
Vitest.verify("uses no future observations and retains correction/cancellation evidence", () => {
  let early = TimelineInspection.replay(Text(source), raw(observations), 5200.0)
  equal(early.frame.phaseId, Some("fight/opening/choice/left"))
  equal(early.trace->Array.length, 2)
  let correction = early.trace->Array.get(1)->Option.getOrThrow
  equal(correction.cancelled->Array.length > 0, true)
  let indexed = observations.observations->Array.mapWithIndex((row, index) => {
    ...row,
    sourceEventIndex: Int.toFloat(index),
  })
  let late = TimelineInspection.replay(
    Text(source),
    raw({...observations, observations: indexed}),
    8500.0,
  )
  equal(late.frame.phaseId, Some("fight/continuation"))
  let last = late.trace->Array.get(late.trace->Array.length - 1)->Option.getOrThrow
  equal(last.sourceEventIndex, Some(2.0))
  equal(last.changedPhase, true)
  equal(late.frame.clocks->Array.some(clock => clock.originMs == 8500.0), true)
  rejects(
    () => TimelineInspection.replay(Text(source), raw(observations), 12001.0),
    Message("Cutoff is outside recording"),
  )
})

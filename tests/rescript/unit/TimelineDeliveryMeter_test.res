module Delivery = TimelineDelivery

type controller
@new external controller: unit => controller = "AbortController"
@get external signal: controller => Delivery.signal = "signal"
@send external abort: controller => unit = "abort"
@module("vite-plus/test") @scope("vi") external fakeTimers: unit => unit = "useFakeTimers"
@module("vite-plus/test") @scope("vi") external realTimers: unit => unit = "useRealTimers"
@module("vite-plus/test") @scope("vi")
external advanceTimers: int => promise<unit> = "advanceTimersByTimeAsync"

let equal = LogTest.equal
let partial = (observed, expected) => observed->Vitest.expect->Vitest.matches(expected)
let sample: Delivery.sample = {
  atMs: 0.0,
  width: 380.0,
  height: 440.0,
  preview: false,
  sourceId: "source",
  copyMs: 2.0,
  acknowledgementMs: 5.0,
}
let record = (recorder, frame) => recorder->Option.forEach(send => send(frame))
let timed = check =>
  async () => {
    fakeTimers()
    try {
      await check()
      realTimers()
    } catch {
    | error =>
      realTimers()
      throw(error)
    }
  }

Vitest.verify("uses frame intervals and keeps copying separate from acknowledgement", () => {
  let frames = [0.0, 16.0, 32.0, 64.0]->Array.map(atMs => {...sample, atMs})
  equal(
    Delivery.summarizeTimelineDelivery(frames, 0.0, 5000.0),
    Some({
      "frames": 4,
      "width": 380.0,
      "height": 440.0,
      "fps": 0.8,
      "durationMs": 5000.0,
      "maxGapMs": 4936.0,
      "intervalP95": 32.0,
      "copyP95": 2.0,
      "acknowledgementP95": 5.0,
    }),
  )
})

Vitest.verifyAsync(
  "keeps a measurement within one size and stops collecting on abort",
  timed(async () => {
    let meter = Delivery.createTimelineDeliveryMeter()
    let lifetime = controller()
    let measured = meter.measure(signal(lifetime))
    let capture = meter.recorder()
    record(capture, sample)
    await advanceTimers(100)
    record(capture, {...sample, width: 600.0, atMs: 100.0})
    record(capture, {...sample, width: 600.0, atMs: 120.0})
    await advanceTimers(5000)
    partial(await measured, {"frames": 2, "durationMs": 5000.0, "width": 600.0})
    let cancelled = meter.measure(signal(lifetime))
    abort(lifetime)
    equal(await cancelled, None)
    equal(meter.recorder(), None)
  }),
)

Vitest.verifyAsync(
  "ignores acknowledgements that belong to a completed measurement",
  timed(async () => {
    let meter = Delivery.createTimelineDeliveryMeter()
    let lifetime = controller()
    let oldMeasure = meter.measure(signal(lifetime))
    let oldFrame = meter.recorder()
    let newMeasure = meter.measure(signal(lifetime))
    let newFrame = meter.recorder()
    record(newFrame, {...sample, atMs: 100.0})
    record(oldFrame, {...sample, atMs: 102.0})
    record(newFrame, {...sample, atMs: 120.0})
    await advanceTimers(5000)
    equal(await oldMeasure, None)
    partial(await newMeasure, {"frames": 2, "fps": 0.4})
  }),
)

Vitest.verify("requires a measured interval before reporting frame statistics", () => {
  let frames = [{...sample, atMs: 4999.0}]
  equal(Delivery.summarizeTimelineDelivery(frames, 4999.0, 5000.0), None)
})

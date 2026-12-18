type sample = {
  atMs: float,
  copyMs: float,
  acknowledgementMs: float,
  width: float,
  height: float,
  preview: bool,
  sourceId: string,
}

type samples = array<sample>

type delivery = {
  frames: int,
  fps: float,
  durationMs: float,
  maxGapMs: float,
  intervalP95: float,
  copyP95: float,
  acknowledgementP95: float,
  width: float,
  height: float,
}

@val @scope("Math")
external ceil: float => float = "ceil"

let percentile95 = values => {
  values->Array.sort(Float.compare)
  let index = Float.toInt(ceil(Int.toFloat(values->Array.length) *. 0.95)) - 1
  values->Array.get(index)->Option.getOr(0.0)
}

let sameSeries = (previous: sample, current: sample) =>
  previous.width == current.width &&
  previous.height == current.height &&
  previous.preview == current.preview &&
  previous.sourceId == current.sourceId

let summarizeTimelineDelivery = (samples: samples, startMs, endMs) => {
  let frames = samples->Array.length
  switch (samples->Array.get(0), samples->Array.get(frames - 1)) {
  | (Some(first), Some(last))
    if frames >= 2 && endMs > startMs && first.atMs >= startMs && last.atMs <= endMs =>
    let previous = ref(first.atMs)
    let intervals =
      samples
      ->Array.slice(~start=1)
      ->Array.map(sample => {
        let interval = sample.atMs -. previous.contents
        previous := sample.atMs
        interval
      })
    let durationMs = endMs -. startMs
    let edgeGap = max(first.atMs -. startMs, endMs -. last.atMs)
    Some({
      frames,
      width: last.width,
      height: last.height,
      durationMs,
      fps: Int.toFloat(frames) *. 1000.0 /. durationMs,
      maxGapMs: intervals->Array.reduce(edgeGap, max),
      intervalP95: percentile95(intervals),
      copyP95: percentile95(samples->Array.map(sample => sample.copyMs)),
      acknowledgementP95: percentile95(samples->Array.map(sample => sample.acknowledgementMs)),
    })
  | _ => None
  }
}

type signal

type timer
type listenerOptions = {once: bool}

@val @scope("performance")
external now: unit => float = "now"

@val external setTimeout: (unit => unit, int) => timer = "setTimeout"
@val external clearTimeout: timer => unit = "clearTimeout"
@get external aborted: signal => bool = "aborted"
@send
external addListener: (signal, string, unit => unit, listenerOptions) => unit = "addEventListener"
@send external removeListener: (signal, string, unit => unit) => unit = "removeEventListener"

type recorder = sample => unit

type meter = {
  recorder: unit => option<recorder>,
  measure: signal => promise<option<delivery>>,
  dispose: unit => unit,
}

type measurement = {record: recorder, cancel: unit => unit}

let createTimelineDeliveryMeter = (): meter => {
  let active: ref<option<measurement>> = ref(None)
  let dispose = () => active.contents->Option.forEach(measurement => measurement.cancel())
  let measure = (signal: signal) => {
    dispose()
    if signal->aborted {
      Promise.resolve(None)
    } else {
      Promise.make((resolve, _) => {
        let samples = ref([])
        let start = ref(now())
        let timer = ref(None)
        let collecting = ref(true)
        let rec finish = report => {
          collecting := false
          let result = report
            ? summarizeTimelineDelivery(samples.contents, start.contents, now())
            : None
          timer.contents->Option.forEach(clearTimeout)
          removeListener(signal, "abort", cancel)
          active := None
          resolve(result)
        }
        and cancel = () => finish(false)
        let schedule = () => {
          timer.contents->Option.forEach(clearTimeout)
          timer := Some(setTimeout(() => finish(true), 5000))
        }
        let record = sample => {
          if collecting.contents {
            let previous = samples.contents->Array.get(samples.contents->Array.length - 1)
            // Resizing or switching between training and live output starts a separate series.
            switch previous {
            | Some(previous) if !sameSeries(previous, sample) =>
              samples := []
              start := sample.atMs
              schedule()
            | _ => ()
            }
            samples.contents->Array.push(sample)
          }
        }
        active := Some({record, cancel})
        schedule()
        addListener(signal, "abort", cancel, {once: true})
      })
    }
  }
  {
    recorder: () => active.contents->Option.map(measurement => measurement.record),
    measure,
    dispose,
  }
}

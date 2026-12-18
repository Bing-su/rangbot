module Stream = SurfaceStream
module Surface = OverlayPreview

type connection = (
  (Stream.channel, Stream.arrayBuffer) => unit,
  (Stream.channel, float, bool, Nullable.t<Stream.diagnosticStatus>) => unit,
  unit => unit,
) => unit => unit
type host = unknown
type performance
type spy<'call>
@module("#src/host/HostClient.res.js") external host: host = "hostClient"
@val external performance: performance = "performance"
@module("vite-plus/test") @scope("vi")
external spyOn: ('target, string) => spy<'call> = "spyOn"
@send external implement: (spy<'call>, 'call) => unit = "mockImplementation"
@module("vite-plus/test") @scope("vi") external useRealTimers: unit => unit = "useRealTimers"
@module("vite-plus/test") @scope("vi") external useFakeTimers: unit => unit = "useFakeTimers"
@module("vite-plus/test") @scope("vi") external restore: unit => unit = "restoreAllMocks"
@module("vite-plus/test") @scope("vi")
external advance: float => promise<unit> = "advanceTimersByTimeAsync"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"
@new external buffer: int => Stream.arrayBuffer = "ArrayBuffer"
@new external clamped: int => Stream.clampedBytes = "Uint8ClampedArray"
@send external fill: (Stream.clampedBytes, int) => Stream.clampedBytes = "fill"
@get_index external byte: (Stream.bytes, int) => int = ""
external canvasPort: 'canvas => Stream.canvas = "%identity"
let equal = LogTest.equal
let partial = EncounterScenario.partial
let checkpoint: Stream.checkpoint = {
  sourceId: "test",
  sequence: 1.0,
  expiresMs: Null.make(3000.0),
  preview: false,
}
let image = (height, intensity): Stream.imageData => {data: clamped(height * 4)->fill(intensity)}
let canvas = (~height=3, ~read=?, ()) =>
  canvasPort({
    "width": 1,
    "height": height,
    "getContext": () => {"getImageData": read->Option.getOr(() => image(height, 128))},
  })

type rig = {
  timeline: Stream.arrayBuffer,
  diagnostic: Stream.arrayBuffer,
  failed: ref<int>,
  disposed: ref<int>,
  posted: array<Stream.frameMessage>,
  cleared: array<Stream.channel>,
  rejectNext: ref<bool>,
  stream: Stream.stream,
  ack: (Stream.channel, float, bool, option<Stream.diagnosticStatus>) => unit,
}
let setup = (): rig => {
  // The bridge validates capacity. Three pixels and one row need only twelve bytes.
  let timeline = buffer(64)
  let alerts = buffer(64)
  let diagnostic = buffer(64)
  let failed = ref(0)
  let disposed = ref(0)
  let posted = []
  let cleared = []
  let rejectNext = ref(false)
  let acknowledge = ref(None)
  let connect: connection = (receive, ack, _) => {
    receive(Timeline, timeline)
    receive(Alerts, alerts)
    receive(Diagnostic, diagnostic)
    acknowledge := Some(ack)
    () => disposed := disposed.contents + 1
  }
  spyOn(host, "connectSurfaces")->implement(connect)
  spyOn(host, "clearOverlays")->implement((channel: Stream.channel) => {
    cleared->Array.push(channel)->ignore
    true
  })
  spyOn(host, "postSurface")->implement((frame: Stream.frameMessage) => {
    posted->Array.push(frame)->ignore
    let accepted = !rejectNext.contents
    rejectNext := false
    accepted
  })
  {
    timeline,
    diagnostic,
    failed,
    disposed,
    posted,
    cleared,
    rejectNext,
    stream: Stream.createSurfaceStream(() => failed := failed.contents + 1, None, None),
    ack: (channel, id, ok, status) =>
      acknowledge.contents->Option.forEach(ack =>
        ack(channel, id, ok, Nullable.fromOption(status))
      ),
  }
}
let frameId = (rig, index) => (rig.posted->Array.get(index)->Option.getOrThrow).frameId
let ack = (rig, channel, index, ~ok=true, ~status=?, ()) =>
  rig.ack(channel, frameId(rig, index), ok, status)
let surfaces = rig => rig.posted->Array.map(frame => frame.surface)
let controlClock = () => {
  let now = ref(0.0)
  spyOn(performance, "now")->implement(() => now.contents)
  now
}
afterEach(() => {
  useRealTimers()
  restore()
})

Vitest.verify(
  "copies pixels once per acknowledgement and ignores acknowledgements for other frames",
  () => {
    let rig = setup()
    let source = canvas()
    rig.stream.send(Timeline, source, checkpoint, true)
    rig.stream.send(Timeline, source, checkpoint, true)
    let firstId = frameId(rig, 0)
    equal(firstId > 0.0, true)
    rig.ack(Timeline, firstId +. 99.0, true, None)
    rig.stream.send(Timeline, source, checkpoint, true)
    equal(rig.posted->Array.length, 1)
    let pixels = Stream.bytes(rig.timeline)
    equal(
      [pixels->byte(0), pixels->byte(1), pixels->byte(2), pixels->byte(3)],
      [128, 128, 128, 128],
    )
    rig.stream.send(Alerts, source, checkpoint, true)
    ack(rig, Timeline, 0, ())
    rig.stream.send(Timeline, source, checkpoint, true)
    partial(
      rig.posted,
      [
        {"surface": "timeline", "frameId": firstId},
        {"surface": "alerts", "frameId": firstId +. 1.0},
        {"surface": "timeline", "frameId": firstId +. 2.0},
      ],
    )
    rig.stream.dispose()
    equal(rig.disposed.contents, 1)
    equal(rig.stream.ready(Timeline), false)
  },
)

Vitest.verify("stops a rejected surface while the other surface remains available", () => {
  let rig = setup()
  rig.stream.send(Alerts, canvas(), checkpoint, true)
  ack(rig, Alerts, 0, ~ok=false, ())
  rig.stream.send(Alerts, canvas(), checkpoint, true)
  equal(rig.stream.ready(Alerts), false)
  equal(rig.stream.ready(Timeline), true)
  equal(rig.failed.contents, 1)
  equal(rig.posted->Array.length, 1)
  equal(rig.cleared, [Stream.Alerts])
})

Vitest.verifyAsync("keeps pending diagnostic and live frames on separate buffers", async () => {
  let rig = setup()
  let live = canvas()
  rig.stream.send(Timeline, live, checkpoint, true)
  ack(rig, Timeline, 0, ())
  let sample = rig.stream.previewDiagnostic(canvas(~read=() => image(3, 64), ()))
  rig.stream.send(Timeline, live, checkpoint, false)
  equal(surfaces(rig), [Stream.Timeline, Diagnostic, Timeline])
  equal(rig.diagnostic->Stream.bytes->byte(0), 64)
  equal(rig.timeline->Stream.bytes->byte(0), 128)
  ack(rig, Diagnostic, 1, ~status=Displayed, ())
  equal(await sample, Stream.Displayed)
})

Vitest.verifyAsync(
  "keeps the live surface usable when the host cannot display a diagnostic preview",
  async () => {
    let rig = setup()
    let sample = rig.stream.previewDiagnostic(canvas())
    ack(rig, Diagnostic, 0, ~status=Unavailable, ())
    equal(await sample, Stream.Unavailable)
    equal(rig.stream.ready(Timeline), true)
    equal(rig.failed.contents, 0)
  },
)

Vitest.verifyAsync(
  "keeps sending live frames when a diagnostic acknowledgement never arrives",
  async () => {
    useFakeTimers()
    let rig = setup()
    let sample = rig.stream.previewDiagnostic(canvas())
    await advance(3001.0)
    equal(await sample, Stream.Failed)
    rig.stream.send(Timeline, canvas(), checkpoint, true)
    equal(surfaces(rig), [Stream.Diagnostic, Timeline])
    equal(rig.stream.deadline()->Option.isSome, true)
    equal(rig.cleared, [])
    equal(rig.failed.contents, 0)
    // Until the host acknowledges that frame, it still owns the diagnostic buffer.
    equal(await rig.stream.previewDiagnostic(canvas()), Stream.Unavailable)
    ack(rig, Diagnostic, 0, ~status=Displayed, ())
    let retry = rig.stream.previewDiagnostic(canvas())
    ack(rig, Diagnostic, 2, ~status=Displayed, ())
    equal(await retry, Stream.Displayed)
  },
)

Vitest.verifyAsync(
  "allows another diagnostic and live frame after a diagnostic send failure",
  async () => {
    let rig = setup()
    rig.rejectNext := true
    equal(await rig.stream.previewDiagnostic(canvas()), Stream.Failed)
    rig.stream.send(Timeline, canvas(), checkpoint, true)
    let sample = rig.stream.previewDiagnostic(canvas())
    ack(rig, Diagnostic, 2, ~status=Displayed, ())
    equal(await sample, Stream.Displayed)
    equal(surfaces(rig), [Stream.Diagnostic, Timeline, Diagnostic])
    equal(rig.cleared, [])
    equal(rig.failed.contents, 0)
  },
)

Vitest.verify(
  "times out even an empty pending frame and suppresses repeated acknowledged clears",
  () => {
    let now = controlClock()
    let rig = setup()
    rig.stream.send(Timeline, canvas(~height=1, ()), checkpoint, true)
    ack(rig, Timeline, 0, ())
    rig.stream.send(Timeline, canvas(~height=1, ()), checkpoint, true)
    equal(rig.posted->Array.length, 1)
    rig.stream.send(Alerts, canvas(~height=1, ()), checkpoint, true)
    now := 3001.0
    rig.stream.send(Alerts, canvas(~height=1, ()), checkpoint, true)
    equal(rig.stream.ready(Alerts), false)
    equal(rig.failed.contents, 1)
    equal(rig.cleared, [Stream.Alerts])
  },
)

Vitest.verify("reports a pending surface as not ready before the next canvas is drawn", () => {
  let rig = setup()
  equal(rig.stream.ready(Timeline), true)
  rig.stream.send(Timeline, canvas(), checkpoint, true)
  equal(rig.stream.ready(Timeline), false)
  equal(rig.stream.ready(Alerts), true)
  ack(rig, Timeline, 0, ())
  equal(rig.stream.ready(Timeline), true)
})

Vitest.verify("detects a missing acknowledgement while checking readiness", () => {
  let now = controlClock()
  let rig = setup()
  rig.stream.send(Alerts, canvas(), checkpoint, true)
  now := 3001.0
  equal(rig.stream.ready(Alerts), false)
  equal(rig.cleared, [Stream.Alerts])
  equal(rig.failed.contents, 1)
})

Vitest.verify("renews a static image checkpoint without reading or rewriting its pixels", () => {
  let rig = setup()
  let reads = ref(0)
  let source = canvas(~read=() => {
    reads := reads.contents + 1
    if reads.contents > 1 {
      JsError.throwWithMessage("Unchanged pixels were read again")
    }
    {Stream.data: clamped(12)}
  }, ())
  rig.stream.send(Alerts, source, checkpoint, true)
  ack(rig, Alerts, 0, ())
  rig.stream.send(
    Alerts,
    source,
    {...checkpoint, sequence: 2.0, expiresMs: Null.make(4000.0)},
    false,
  )
  equal(reads.contents, 1)
  partial(
    rig.posted->Array.at(-1),
    {"frameId": frameId(rig, 0) +. 1.0, "sequence": 2.0, "expiresMs": 4000.0},
  )
  equal(rig.stream.deadline()->Option.isSome, true)
})

Vitest.verify(
  "an acknowledgement from a disposed stream cannot unlock a replacement buffer",
  () => {
    let previous = setup()
    previous.stream.send(Timeline, canvas(), checkpoint, true)
    let oldFrame = previous.posted->Array.get(0)->Option.getOrThrow
    previous.stream.dispose()
    restore()
    let current = setup()
    current.stream.send(Timeline, canvas(), checkpoint, true)
    current.ack(Timeline, oldFrame.frameId, true, None)
    equal(current.stream.ready(Timeline), false)
    let currentFrame = current.posted->Array.get(0)->Option.getOrThrow
    current.ack(Timeline, currentFrame.frameId, true, None)
    equal(current.stream.ready(Timeline), true)
    current.stream.dispose()
  },
)

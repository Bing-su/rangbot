module Router = EncounterRouter
module Cursor = ReplayTimeline
type fakeClock = {"toFake": array<string>}
@module("vite-plus/test") @scope("vi") external fakeTimers: fakeClock => unit = "useFakeTimers"
@module("vite-plus/test") @scope("vi") external realTimers: unit => unit = "useRealTimers"
@module("vite-plus/test") @scope("vi") external advance: float => unit = "advanceTimersByTime"
external snapshot: 'wire => ReplayRecording.input = "%identity"
let equal = LogTest.equal
let partial = EncounterScenario.partial

let source = (id, zoneId, timeline): Router.route => {
  id,
  encounter: Replay.raw({"zoneId": zoneId, "timeline": timeline}),
}
let inputs = sourceId => [
  snapshot({
    "kind": "zoneSnapshot",
    "zoneId": "86",
    "elapsedMs": 0,
    "sequence": 1,
    "sourceId": sourceId,
  }),
  {
    OrderedInputCodec.kind: "log",
    imported: false,
    elapsedMs: 0.0,
    sequence: 2.0,
    sourceId,
    line: "[12:00:00.000] ChatLog 00:0038::start",
  },
]
let tick = (sourceId, sequence, elapsedMs): ReplayRecording.input => {
  kind: "tick",
  sequence,
  elapsedMs,
  sourceId,
}
let collect = (route, sourceId, recording: Replay.inputs) => {
  let state = ref(Router.create([route], sourceId, None))
  let collector = Cursor.collectReplayTimeline(Replay.recordedInputs(recording))
  recording.inputs->Array.forEachWithIndex((input, index) => {
    recording.logLanguageChanges
    ->Option.flatMap(changes => changes->Array.find(change => change.inputIndex == index))
    ->Option.forEach(change =>
      state := Router.router.setContext(state.contents, {logLanguage: change.logLanguage})
    )
    state := Router.router.step(state.contents, Replay.raw(input)).state
    collector.append(state.contents, input.elapsedMs)
  })
  (collector.finish()->Option.getOrThrow, state.contents)
}

Vitest.verify("projects sparse replay between inputs without advancing the recorded cursor", () => {
  let sourceId = "sparse"
  let route = source(
    "test",
    "86",
    `timeline 2 "Example" {
    start GameLog code="0038" line="start"
    event hit 1 name=Hit duration=2
  }`,
  )
  let (timeline, state) = collect(
    route,
    sourceId,
    {
      inputs: inputs(sourceId)->Array.concat([tick(sourceId, 3.0, 6000.0)]),
    },
  )
  let cursor = timeline.createCursor()
  let at = atMs => Router.router.timeline(cursor.seek(atMs), Some({atMs: atMs})).display
  partial(at(2000.0), [{"active": true, "remainingMs": 1000.0}])
  equal(at(4000.0), [])
  partial(at(500.0), [{"active": false, "remainingMs": 500.0}])
  equal(cursor.nextInputMs(), Some(6000.0))
  equal(cursor.seek(6000.0), state)
})

let createRecordedTimeline = () => {
  let sourceId = "seek-test"
  let route = source(
    "example",
    "86",
    `timeline 2 "Example" {
    start GameLog code="0038" line="start"
    event hit 18 name="Hit"
  }`,
  )
  let ticks = Array.fromInitializer(~length=290, index =>
    tick(sourceId, Int.toFloat(index + 3), Int.toFloat(100 + index / 2 * 100))
  )
  let (timeline, _) = collect(
    route,
    sourceId,
    {
      inputs: inputs(sourceId)->Array.concat(ticks),
      logLanguageChanges: [
        {inputIndex: 2, logLanguage: "ko"},
        {inputIndex: 129, logLanguage: "ja"},
      ],
    },
  )
  timeline
}

Vitest.verify("seeks across checkpoints, preserving the order of inputs with the same time", () => {
  let timeline = createRecordedTimeline()
  partial(timeline, {"startMs": 0.0, "firstTimelineMs": 0.0, "endMs": 14500.0})
  let cursor = timeline.createCursor()
  let last = cursor.seek(14500.0)
  equal(last.session.sequence, Some(292.0))
  equal(cursor.seek(0.0).session.sequence, Some(2.0))
  equal(cursor.nextInputMs(), Some(100.0))
  equal(cursor.seek(6510.0).session.sequence, Some(132.0))
  equal(cursor.nextInputMs(), Some(6600.0))
})

Vitest.verify(
  "restores detected languages on forward and backward seeks across checkpoints",
  () => {
    let cursor = createRecordedTimeline().createCursor()
    let languageAt = time => cursor.seek(time).session.context.logLanguage
    equal(languageAt(6510.0), "ja")
    equal(languageAt(100.0), "ko")
    equal(languageAt(0.0), "unknown")
    equal(languageAt(6400.0), "ja")
  },
)

let withPlayback = run => {
  let timeline = createRecordedTimeline()
  fakeTimers({"toFake": ["setTimeout", "clearTimeout", "performance"]})
  let playback = ReplayPlaybackStore.createReplayPlayback(timeline)
  let cleanup = () => {
    playback.dispose()
    realTimers()
  }
  try {
    run(playback)
    cleanup()
  } catch {
  | error =>
    cleanup()
    throw(error)
  }
}

Vitest.verify("publishes a single paused sample at the current wall time", () => {
  withPlayback(playback => {
    playback.toggle()
    advance(255.0)
    partial(playback.getSnapshot(), {"playing": true, "positionMs": 200.0})
    let notifications = ref(0)
    let unsubscribe = playback.subscribe(() => notifications := notifications.contents + 1)
    playback.toggle()
    equal(notifications.contents, 1)
    partial(playback.getSnapshot(), {"playing": false, "positionMs": 255.0})
    equal(playback.getSnapshot().routed.session.sequence, Some(6.0))
    advance(500.0)
    equal(notifications.contents, 1)
    unsubscribe()
  })
})

Vitest.verify(
  "restarts from the first timeline after the end and cancels playback on disposal",
  () => {
    withPlayback(playback => {
      playback.seek(14500.0)
      playback.toggle()
      partial(playback.getSnapshot(), {"playing": true, "positionMs": 0.0, "seekRevision": 2})
      playback.dispose()
      let notifications = ref(0)
      let unsubscribe = playback.subscribe(() => notifications := notifications.contents + 1)
      advance(500.0)
      equal(notifications.contents, 0)
      unsubscribe()
    })
  },
)

Vitest.verify("a seek during playback notification stops the previous timer", () => {
  withPlayback(playback => {
    let unsubscribe = playback.subscribe(
      () => {
        if playback.getSnapshot().playing {
          playback.seek(6510.0)
        }
      },
    )
    playback.toggle()
    unsubscribe()
    advance(500.0)
    partial(playback.getSnapshot(), {"positionMs": 6510.0, "playing": false})
  })
})

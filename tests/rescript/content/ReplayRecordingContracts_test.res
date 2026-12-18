module Router = EncounterRouter
module Recording = ReplayRecording
type scenario = {inputs: array<unknown>, frames: array<RoutedSession.stepResult>}
@val @scope("JSON") external parse: string => unknown = "parse"
@val @scope("JSON") external encode: 'value => string = "stringify"
@val @scope("Object") external assign: (dict<unit>, 'base, 'patch) => unknown = "assign"
@val @scope("Number") external maximum: float = "MAX_SAFE_INTEGER"
@val external copy: 'value => 'value = "structuredClone"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsError: (Vitest.matcher, 'constructor) => unit = "toThrow"
@module("zod") external zodError: unknown = "ZodError"
@send external next: Replay.generator => Replay.iteration = "next"
@val @scope("Iterator")
external stream: Replay.generator => Iterator.t<Replay.entry> = "from"
let equal = LogTest.equal
let strict = (actual, expected) => Vitest.expect(actual)->LogTest.strictlyEqual(expected)
let different = EncounterTimelineScenario.different
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let merge = (base, patch) => assign(dict{}, base, patch)
let encoded = value => value->encode->parse
let read = Recording.read
let bytes = value =>
  Recording.createEncoder()->Recording.encode(encode(value))->TypedArray.byteLength->Int.toFloat
let metadata: Recording.metadata = {
  formatVersion: 1,
  revision: "synthetic-test-revision",
  encounterIds: ["dt-raid-r1n", "dt-raid-r3s"],
  sourceId: "recorded-source",
  context: {logLanguage: "en", options: dict{"barbarousBarrageKnockback": "all"}},
  contentLanguage: "ko",
}
let sourceId = metadata.sourceId
let route = (entry: EncounterRegistry.registration): Router.route => {
  id: entry.id,
  encounter: Replay.raw(entry.encounter),
  zoneIds: entry.zoneIds,
}
let encounters =
  metadata.encounterIds->Array.map(id =>
    EncounterRegistry.registry->Array.find(entry => entry.id == id)->Option.getOrThrow->route
  )
let openRecording = inputs => merge(metadata, {"inputs": inputs})
let zone = {
  "sourceId": sourceId,
  "kind": "zoneSnapshot",
  "sequence": 1,
  "elapsedMs": 0,
  "zoneId": "4CE",
}
let tick = (sequence, elapsedMs, ~source=sourceId, ()) =>
  Replay.raw({"sourceId": source, "sequence": sequence, "elapsedMs": elapsedMs, "kind": "tick"})
let opening = [
  Replay.raw(zone),
  Replay.raw({
    "sourceId": sourceId,
    "kind": "playerSnapshot",
    "sequence": 2,
    "elapsedMs": 0,
    "playerId": "10000001",
    "playerName": "Player",
    "job": 24,
  }),
  Replay.raw({
    "sourceId": sourceId,
    "kind": "log",
    "sequence": 3,
    "elapsedMs": 100,
    "imported": false,
    "line": "[12:00:00.000] Tether 23:40000002:Brute Distortion:10000001:Player:0000:0000:0112:0000:0000:0000",
  }),
]

let recordScenario = (): scenario => {
  let inputs = opening->Array.copy
  let current = ref(Router.create(encounters, sourceId, Some(metadata.context)))
  let step = input => {
    let frame = Router.router.step(current.contents, input)
    current := frame.state
    frame
  }
  let frames = inputs->Array.map(step)
  let request = at(current.contents.session.positionRequests, 0)
  [(4, 1050, 0), (5, 1080, 1080)]->Array.forEach(((sequence, elapsedMs, sampledAtMs)) => {
    let input = Replay.raw({
      "kind": "positionQueryResult",
      "sequence": sequence,
      "elapsedMs": elapsedMs,
      "sourceId": sourceId,
      "requestId": request.requestId,
      "result": {
        "kind": "positions",
        "positions": [{"actorId": "40000002", "sampledAtMs": sampledAtMs, "x": 100, "y": 80}],
      },
    })
    inputs->Array.push(input)->ignore
    frames->Array.push(step(input))->ignore
  })
  {inputs, frames}
}
let routed = (encounters, recording: Recording.recording) =>
  Replay.runRouted(encounters, recording.sourceId, recording.inputs, Some(recording.context))
let run = input => Replay.runRecording(encounters, input)
let create = () => Recording.createReplayRecorder(metadata)
let tether = [
  {"contentId": "dt-raid-r3s", "messageKey": "tethered", "dueMs": 1080, "values": {"dir": "N"}},
]

Vitest.verify(
  "round-trips stale and fresh replies with the same registration order as the live router",
  () => {
    let {inputs, frames} = recordScenario()
    let original = openRecording(inputs)
    let recorder = create()
    inputs->Array.forEach(input => equal(recorder.append(input, None), Recording.Recording))
    recorder.stop()
    let recording = read(recorder.snapshot()->encoded)
    let replayed = routed(encounters, recording)
    equal(recording, original)
    let request = at(at(frames, 2).state.session.positionRequests, 0)
    different(request.requestId, "3:1")
    strict(replayed.frames, frames)
    equal(at(replayed.frames, 3).state.session.alerts, [])
    partial(replayed.current.session.alerts, tether)
    equal(routed([at(encounters, 1), at(encounters, 0)], recording).current.session.alerts, [])
  },
)

Vitest.verify("stops at the exact UTF-8 export limit without evicting the recorded prefix", () => {
  let first = {
    "sourceId": sourceId,
    "sequence": 1,
    "elapsedMs": 0,
    "kind": "log",
    "imported": false,
    "line": "한글 😀",
  }
  let prefix = openRecording([first])
  let limit = bytes(prefix)
  let recorder = Recording.createReplayRecorder(metadata, ~maximumBytes=limit)
  equal(recorder.append(Replay.raw(first), None), Recording.Recording)
  equal(recorder.bytes, limit)
  equal(recorder.append(merge(first, {"sequence": 2}), None), Recording.Limit)
  equal(recorder.append(tick(3.0, 1.0, ()), None), Recording.Limit)
  recorder.stop()
  equal(recorder.status, Recording.Limit)
  equal(recorder.snapshot(), prefix)
})

Vitest.verify("owns its inputs and exports independent snapshots", () => {
  let header = copy(metadata)
  let recorder = Recording.createReplayRecorder(header)
  let input = copy(zone)
  recorder.append(Replay.raw(input), None)->ignore
  header.context.options->Option.getOrThrow->Dict.set("barbarousBarrageKnockback", "none")
  equal(LogTest.set(input, "elapsedMs", 900), true)
  let first = recorder.snapshot()
  first.context.options->Option.getOrThrow->Dict.set("barbarousBarrageKnockback", "first")
  partial(
    recorder.snapshot(),
    {
      "context": {"options": {"barbarousBarrageKnockback": "all"}},
      "inputs": [{"elapsedMs": 0}],
    },
  )
  recorder.stop()
  equal(recorder.append(merge(input, {"sequence": 2}), None), Recording.Stopped)
  equal(recorder.snapshot().inputs->Array.length, 1)
})

[
  tick(2.0, 11.0, ~source="other", ()),
  tick(1.0, 11.0, ()),
  tick(2.0, 9.0, ()),
  tick(2.0, -1.0, ()),
  merge(tick(2.0, 11.0, ()), {"kind": "unknown"}),
]->Array.forEach(input =>
  Vitest.verify("stops before an invalid input can leave a hidden hole: " ++ encode(input), () => {
    let recorder = create()
    recorder.append(merge(zone, {"elapsedMs": 10}), None)->ignore
    equal(recorder.append(input, None), Recording.InvalidInput)
    equal(recorder.append(tick(3.0, 12.0, ()), None), Recording.InvalidInput)
    equal(recorder.snapshot().inputs->Array.length, 1)
  })
)

Vitest.verify(
  "rejects an invalid limit or metadata that cannot fit before collection begins",
  () => {
    Vitest.expect(() => Recording.createReplayRecorder(metadata, ~maximumBytes=0.0))->throws(
      "Too small",
    )
    Vitest.expect(() => Recording.createReplayRecorder(metadata, ~maximumBytes=1.0))->throws(
      "Replay metadata exceeds the recording limit",
    )
  },
)

Vitest.verify(
  "retains exact overlay JSON tokens and unavailable replies without inventing evidence",
  () => {
    let payload = `{"type":"CombatantMemory","id":9007199254740993}`
    let original = openRecording([
      Replay.raw({
        "sourceId": sourceId,
        "sequence": 1,
        "elapsedMs": 0,
        "kind": "overlayEvent",
        "imported": false,
        "payload": payload,
      }),
      Replay.raw({
        "sourceId": sourceId,
        "sequence": 2,
        "elapsedMs": 1,
        "kind": "positionQueryResult",
        "requestId": "1:0",
        "result": {"kind": "unavailable"},
      }),
    ])
    equal(read(encoded(original)), original)
  },
)

[
  Replay.raw({"formatVersion": 2}),
  Replay.raw({"revision": ""}),
  Replay.raw({"context": {"options": dict{}}}),
  Replay.raw({
    "inputs": [
      {
        "kind": "positionQueryResult",
        "requestId": "3:1",
        "result": {"kind": "positions", "positions": [{"x": "unknown"}]},
      },
    ],
  }),
]->Array.forEach(invalid =>
  Vitest.verify(
    "rejects an unsupported or incomplete recording envelope: " ++ encode(invalid),
    () => {
      Vitest.expect(() => run(merge(openRecording([]), invalid)))->throwsError(zodError)
    },
  )
)

[
  (tick(2.0, 1.0, ~source="wrong-source", ()), "Unexpected input source"),
  (tick(1.0, 1.0, ()), "Input sequence is out of order"),
]->Array.forEach(((input, error)) =>
  Vitest.verify("keeps ordered-adapter rejection for " ++ error ++ " after import", () => {
    let recording = read(openRecording([Replay.raw(zone), input]))
    Vitest.expect(() => run(Replay.raw(recording)))->throws(error)
  })
)

Vitest.verify(
  "loads a recording in its original registration order from the available registry",
  () => {
    let {inputs, frames} = recordScenario()
    let available = EncounterRegistry.registry->Array.map(route)->Array.toReversed
    let replayed = Replay.runRecording(available, openRecording(inputs))
    strict(replayed.frames, frames)
    partial(replayed.current.session.alerts, tether)
  },
)

Vitest.verify(
  "reports an unavailable recorded encounter instead of silently replaying a subset",
  () => {
    Vitest.expect(() => Replay.runRecording([], openRecording([])))->throws(
      "Recording encounter is unavailable: dt-raid-r1n",
    )
  },
)

Vitest.verify("replays another revision without changing recorded evidence", () => {
  let {inputs} = recordScenario()
  let recording = openRecording(inputs)
  let serialized = encode(recording)
  let original = run(recording)
  let compared = run(merge(recording, {"revision": "another-build"}))
  strict(compared, original)
  equal(encode(recording), serialized)
  Vitest.expect(() => Replay.runRecording([], recording))->throws(
    "Recording encounter is unavailable",
  )
})

Vitest.verify(
  "rejects ambiguous available registrations and duplicate recorded registrations",
  () => {
    Vitest.expect(() =>
      Replay.runRecording(encounters->Array.concat(encounters), openRecording([]))
    )->throws("Available encounter IDs must be unique")
    Vitest.expect(() =>
      run(merge(openRecording([]), {"encounterIds": ["dt-raid-r1n", "dt-raid-r1n"]}))
    )->throws("Encounter IDs must be unique")
  },
)

Vitest.verify(
  "streams the same query-dependent frames without retaining a history in the iterator",
  () => {
    let {inputs, frames} = recordScenario()
    let recording = read(openRecording(inputs))
    let playback = Replay.recordingFrames(encounters, recording)
    frames->Array.forEachWithIndex((frame, index) =>
      strict(
        playback->next,
        {"done": false, "value": {"input": at(recording.inputs, index), "frame": frame}},
      )
    )
    strict(
      playback->next,
      {"done": true, "value": frames->Array.at(-1)->Option.map(frame => frame.state)},
    )
  },
)

let lazyInputs = () => openRecording([Replay.raw(zone), tick(2.0, 1.0, ~source="wrong-source", ())])

Vitest.verify("does not process a later input until the consumer requests its frame", () => {
  let playback = Replay.recordingFrames(encounters, read(lazyInputs()))
  equal(next(playback).done, false)
  Vitest.expect(() => playback->next)->throws("Unexpected input source")
})

Vitest.verify("returns the initial router state for an empty recording", () => {
  let recording = openRecording([])
  let initial = Router.create(encounters, sourceId, Some(metadata.context))
  strict(
    Replay.recordingFrames(encounters, read(recording))->next,
    {"done": true, "value": initial},
  )
  strict(run(recording), {"current": initial, "frames": []})
})

Vitest.verify("allows the consumer to stop before a later invalid input is executed", () => {
  let playback = Replay.recordingFrames(encounters, read(lazyInputs()))
  let frames = playback->stream->Iterator.take(1)->Array.fromIterator
  equal(at(frames, 0).frame.state.session.sequence, Some(1.0))
  equal(playback->next, {"done": true, "value": None})
})

Vitest.verify(
  "accounts for detection before the first input without leaving a dangling change at the byte limit",
  () => {
    let input = tick(1.0, 0.0, ())
    let recorder = create()
    recorder.append(input, Some("ko"))->ignore
    let saved = recorder.snapshot()
    equal(run(Replay.raw(saved)).current.session.context.logLanguage, "ko")
    let limited = Recording.createReplayRecorder(metadata, ~maximumBytes=bytes(saved) -. 1.0)
    equal(limited.append(input, Some("ko")), Recording.Limit)
    equal(limited.snapshot(), openRecording([]))
    [[1], [0, 0], [-1]]->Array.forEach(indices => {
      let changes =
        indices->Array.map(inputIndex => {"inputIndex": inputIndex, "logLanguage": "ja"})
      let invalid = merge(saved, {"logLanguageChanges": changes})
      equal(ZodSchema.safeParse(ReplayCodecs.replayRecordingSchema, invalid).data, None)
    })
  },
)

Vitest.verify(
  "closes a recording on explicit source loss and rejects a late log during playback",
  () => {
    let recorder = create()
    let ending = Replay.raw({
      "sourceId": sourceId,
      "kind": "sourceLost",
      "sequence": 1,
      "elapsedMs": 1,
    })
    let late = Replay.raw({
      "sourceId": sourceId,
      "kind": "log",
      "sequence": 2,
      "elapsedMs": 2,
      "imported": false,
      "line": "[12:00:00.000] Territory 01:86:Zone",
    })
    equal(recorder.append(ending, None), Recording.Stopped)
    equal(recorder.append(late, None), Recording.Stopped)
    equal(recorder.snapshot().inputs, [ending])
    Vitest.expect(() => run(openRecording([ending, late])))->throws(
      "Recording input at index 1 follows sourceLost",
    )
  },
)

Vitest.verify(
  "preserves gaps and recovery near the safe integer limit through JSON playback",
  () => {
    let recorder = create()
    [maximum -. 3.0, maximum -. 1.0, maximum]->Array.forEach(sequence =>
      equal(recorder.append(tick(sequence, maximum, ()), None), Recording.Recording)
    )
    let result = run(recorder.snapshot()->encoded)
    equal(
      result.frames->Array.map(frame => frame.outcome),
      [InputAdapter.Processed, Discontinuity, Processed],
    )
    partial(result.current.session, {"sequence": maximum, "elapsedMs": maximum})
  },
)

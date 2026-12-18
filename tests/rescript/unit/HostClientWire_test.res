module Host = HostClient
type event
type eventTarget
type listener = event => unit
type bridge = {
  addEventListener: (string, listener) => unit,
  removeEventListener: (string, listener) => unit,
  postMessage?: string => unit,
  releaseBuffer?: Host.sharedBuffer => unit,
}
type transport = {target: eventTarget, sent: array<string>, fail: ref<bool>, removed: ref<int>}
type configError = {expected: unknown}
@module("$project/tests/fixtures/input-config-errors.json")
external errors: dict<configError> = "default"
@module("$project/tests/fixtures/overlay-input.json") external wire: array<unknown> = "default"
@module("vite-plus/test") @scope("vi") external stub: (string, 'value) => unit = "stubGlobal"
@module("vite-plus/test") @scope("vi") external restore: unit => unit = "unstubAllGlobals"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"
@new external target: unit => eventTarget = "EventTarget"
@new external message: (string, {"data": 'value}) => event = "MessageEvent"
@send external add: (eventTarget, string, listener) => unit = "addEventListener"
@send external remove: (eventTarget, string, listener) => unit = "removeEventListener"
@send external dispatch: (eventTarget, event) => bool = "dispatchEvent"
@val @scope("Object") external assign: (dict<unit>, 'a, 'b) => unknown = "assign"
external chatRules: 'value => Host.chatRequest = "%identity"

let check = (title, run) => Vitest.verify("experimental host messages " ++ title, run)
let checkAsync = (title, run) => Vitest.verifyAsync("experimental host messages " ++ title, run)
let equal = LogTest.equal
let partial = EncounterScenario.partial
let merge = (value, patch) => assign(dict{}, value, patch)
let emit = (target, data) => target->dispatch(message("message", {"data": data}))->ignore
let at = EncounterScenario.at
let install = (~canPost=true, ~respond=?, ~releaseBuffer=?, ()): transport => {
  let target = target()
  let sent = []
  let fail = ref(false)
  let removed = ref(0)
  let send = message => {
    if fail.contents {
      JsError.throwWithMessage("Disconnected")
    }
    sent->Array.push(message)->ignore
    respond->Option.forEach(reply => reply(target, message))
  }
  let bridge: bridge = {
    addEventListener: (name, listener) => target->add(name, listener),
    removeEventListener: (name, listener) => {
      removed := removed.contents + 1
      target->remove(name, listener)
    },
    ?releaseBuffer,
    postMessage: ?(canPost ? Some(send) : None),
  }
  stub("chrome", {"webview": bridge})
  {target, sent, fail, removed}
}
afterEach(restore)

[
  (
    () => Host.requestStart(chatRules([{"code": "003a", "mode": "exact", "text": "Ready"}])),
    "rangbot:start:[{\"code\":\"003A\",\"mode\":\"exact\",\"text\":\"Ready\"}]",
  ),
  (() => Host.setScale(125.0), "rangbot:scale:125"),
  (() => Host.setPositioning(Cancel, Some(AlertsPosition)), "rangbot:position:alerts:cancel"),
  (() => Host.previewSurface(AlertsPosition), "rangbot:surface-preview:alerts"),
  (
    () =>
      Host.restorePosition(
        {left: -10.0, top: 20.0},
        Some(AlertsPosition),
        Some({width: 300, height: 200}),
      ),
    "rangbot:position:alerts:set:-10,20,300,200",
  ),
  (
    () => Host.requestPacketCapture(Begin({build: "7.3", region: "Global", groups: ["Actor"]})),
    "rangbot:capture:start:7.3:Global:Actor",
  ),
]->Array.forEach(((send, encoded)) =>
  check("preserves command encoding and reports send failures: " ++ encoded, () => {
    stub("chrome", None)
    equal(send(), false)
    let transport = install()
    equal(send(), true)
    equal(transport.sent, [encoded])
    transport.fail := true
    equal(send(), false)
  })
)

check("keeps invalid settings and oversized start payloads out of the transport", () => {
  let transport = install()
  equal(Host.requestStart(chatRules(Null.null)), false)
  let rules = Array.fromInitializer(~length=256, _ =>
    {"code": "0038", "mode": "exact", "text": "x"->String.repeat(256)}
  )
  equal(Host.requestStart(chatRules(rules)), false)
  equal(Host.setScale(126.0), false)
  equal(Host.restorePosition({left: 0.5, top: 0.0}, None, None), false)
  equal(
    Host.restorePosition(
      {left: 0.0, top: 0.0},
      Some(AlertsPosition),
      Some({width: 1, height: 200}),
    ),
    false,
  )
  equal(transport.sent, [])
})

check("validates preview and capture messages and removes both listeners", () => {
  let transport = install(~canPost=false, ())
  let previews = []
  let captures = []
  let replays = []
  let stopPreview = Host.listenSurfacePreview((surface, ok) =>
    previews->Array.push((surface, ok))->ignore
  )
  let stopCapture = Host.listenPacketCapture(
    status => captures->Array.push(status)->ignore,
    status => replays->Array.push(status)->ignore,
  )
  let status = {
    "kind": "packetCaptureStatus",
    "status": "Idle",
    "build": Null.null,
    "region": Null.null,
    "groups": [],
    "captureOnlyGroups": [],
    "layouts": Null.null,
    "samples": [],
  }
  let preview = {"kind": "surfacePreviewStatus", "surface": "alerts", "ok": true}
  let replay = {"kind": "packetReplayStatus", "status": "Completed"}
  transport.target->emit(preview)
  transport.target->emit({"kind": "surfacePreviewStatus", "surface": "unknown", "ok": true})
  transport.target->emit(status)
  transport.target->emit(merge(status, {"status": "unknown"}))
  transport.target->emit(replay)
  transport.target->emit({"kind": "packetReplayStatus", "status": "unknown"})
  stopPreview()
  stopCapture()
  transport.target->emit(preview)
  transport.target->emit(status)
  transport.target->emit(replay)
  equal(previews, [(Host.AlertsPosition, true)])
  equal(captures, [status])
  equal(replays, ["Completed"])
})

checkAsync("matches the current diagnostic request and removes the response listener", async () => {
  let evidence = {
    "actVersion": "3.8",
    "captureStarted": false,
    "captureStopped": false,
    "captureSaved": false,
    "captureStatus": "Idle",
    "gameSourceLost": Null.null,
    "packetProfileIssue": Null.null,
    "packetAttachAttempts": 1,
    "packetAttachFailures": 0,
    "packetAttachLogId": Null.null,
    "packetHeaderChecks": 0,
    "territoryResets": 0,
    "unsupportedFamilies": [],
    "packetInvalidFrames": 0,
    "gameBuild": Null.null,
    "inputSource": Null.null,
    "kind": "hostDiagnostics",
    "overlayWidth": Null.null,
    "overlayHeight": Null.null,
    "overlayPositionVisible": Null.null,
    "overlayFrameSequence": Null.null,
    "overlayReady": true,
    "packetCallbacks": 0,
    "packetFamilies": [],
    "packetProfile": "WaitingForBuild",
    "packetSubscribed": true,
    "pluginVersion": "1.0",
    "processSubscribed": true,
    "region": Null.null,
    "replayEvidence": {
      "build": "2026.11.03.0000.0000",
      "elapsedMs": 60,
      "emittingPackets": 1,
      "lengthMismatch": 1,
      "noOutput": 0,
      "packets": 3,
      "produced": 2,
      "profileMatched": true,
      "region": "Korean",
      "regionSource": "operator",
      "rejected": 0,
      "truncated": 0,
      "unknownOpcode": 1,
    },
    "replayStatus": "Completed",
  }
  let transport = install(~respond=(target, message) => {
    let requestId = message->String.split(":")->Array.at(-1)->Option.getOrThrow
    target->emit(merge(evidence, {"overlayReady": false, "requestId": "old"}))
    target->emit(merge(evidence, {"requestId": requestId}))
  }, ())
  partial(await Host.probe(), {"evidence": evidence, "status": "received"})
  equal(transport.removed.contents, 1)
})

let input = () => {
  let transport = install()
  let received = []
  let stop = Host.listenInput({
    receive: event => received->Array.push(Replay.raw(event))->ignore,
    onConnecting: () => (),
    startRequest: () => true,
    acceptsSource: (_, _) => true,
  })
  (transport.target, received, stop)
}
let last = values => values->Array.at(-1)

check("passes producer JSON text intact and reports invalid overlay event envelopes", () => {
  let (target, received, stop) = input()
  let event = at(wire, 0)
  target->emit(event)
  equal(last(received), Some(event))
  target->emit({"kind": "overlayStatus", "ok": true})
  equal(received->Array.length, 1)
  target->emit(merge(event, {"payload": {"type": "PartyChanged"}}))
  equal(last(received), Some(Replay.raw("invalid")))
  let started = {"kind": "inputStarted", "sourceId": "test"}
  target->emit(started)
  equal(last(received), Some(Replay.raw(started)))
  target->emit({"kind": "inputStarted", "sourceId": ""})
  equal(last(received), Some(Replay.raw("invalid")))
  target->emit({"kind": "inputConfigError"})
  let rejections = errors->Dict.valuesToArray->Array.map(item => item.expected)
  rejections->Array.forEach(data => emit(target, data))
  let invalid = Replay.raw("invalid")
  equal(received, [event, invalid, Replay.raw(started), invalid, invalid]->Array.concat(rejections))
  stop()
})

check("accepts a native-table position reply larger than the former 8 KiB limit", () => {
  let (target, received, stop) = input()
  let positions = Array.fromInitializer(~length=629, index =>
    {
      "actorId": LogTest.Check.hex(Int.toFloat(index + 1))
      ->String.padStart(8, "0")
      ->String.toUpperCase,
      "sampledAtMs": 10.0,
      "x": 1.0,
      "y": 2.0,
    }
  )
  let result = {"kind": "positions", "positions": positions}
  let payload = EncounterDriver.json({"requestId": "2:0", "result": result})
  let header = {
    "kind": "positionQueryResult",
    "sourceId": "positions",
    "sequence": 3.0,
    "elapsedMs": 10.0,
  }
  let direct = merge(header, {"requestId": "2:0", "result": result})
  target->emit(merge(header, {"payload": payload}))
  equal(payload->String.length > 8192, true)
  equal(last(received), Some(direct))
  received->Array.splice(~start=0, ~remove=received->Array.length, ~insert=[])
  target->emit(direct)
  equal(received, [direct])
  target->emit(merge(header, {"payload": " "->String.repeat(256 * 1024 + 1)}))
  equal(last(received), Some(Replay.raw("invalid")))
  stop()
})

check("removes the listener when the view is disposed", () => {
  let transport = install(~canPost=false, ())
  let calls = ref(0)
  let stop = Host.listen(_ => calls := calls.contents + 1)
  let counts = {"imported": 0, "kind": "spikeCounts", "live": 0}
  transport.target->emit(counts)
  equal(calls.contents, 1)
  stop()
  transport.target->emit(counts)
  equal(calls.contents, 1)
})

let positionRequest: Host.positionRequest = {
  requestId: "2:0",
  issuedSequence: 7.0,
  expiresAtMs: 1200.0,
  maxAgeMs: 100.0,
}
[
  ({...positionRequest, bnpcId: 17327.0}, "0||npc:43AF"),
  ({...positionRequest, actorIds: ["10FF0001"]}, "0||10FF0001"),
  ({...positionRequest, targetName: "Dummy: A|B"}, "0||name:4D0:Dummy: A|B"),
  (
    {
      ...positionRequest,
      actorIds: ["10FF0001"],
      notBeforeMs: 300.0,
      required: [Heading, Health],
    },
    "300|heading,health|10FF0001",
  ),
]->Array.forEach(((selection, selectionWire)) =>
  Vitest.verify("sends freshness with the " ++ selectionWire ++ " selection", () => {
    let transport = install()
    Host.requestPositions("source", "4D0", selection)
    equal(transport.sent, ["rangbot:query-positions:source|7|2:0|100|1200|" ++ selectionWire])
  })
)

@new external makeBuffer: int => Host.sharedBuffer = "ArrayBuffer"
@val @scope("Object") external attachBuffer: (event, 'fields) => event = "assign"
let deliverBuffer = (~surface="timeline", target, buffer) => {
  let event = attachBuffer(
    message("sharedbufferreceived", {"data": None}),
    {
      "additionalData": {"kind": "overlayBuffer", "surface": surface, "capacity": 5760000},
      "getBuffer": () => buffer,
    },
  )
  target->dispatch(event)->ignore
}

check("releases rejected and replaced surface buffers exactly once", () => {
  let released = []
  let transport = install(~releaseBuffer=buffer => released->Array.push(buffer), ())
  let failures = ref(0)
  let received = []
  let stop = Host.connectSurfaces(
    (_, buffer) => received->Array.push(buffer),
    (_, _, _, _) => (),
    () => failures := failures.contents + 1,
  )
  let invalid = makeBuffer(1)
  let first = makeBuffer(5760000)
  let replacement = makeBuffer(5760000)
  deliverBuffer(transport.target, invalid)
  deliverBuffer(transport.target, first)
  deliverBuffer(transport.target, first)
  deliverBuffer(transport.target, replacement)
  equal(failures.contents, 1)
  equal(received->Array.length, 2)
  equal(released->Array.length, 2)
  equal(at(released, 0) === invalid, true)
  equal(at(released, 1) === first, true)
  stop()
  stop()
  equal(released->Array.length, 3)
  equal(at(released, 2) === replacement, true)
})

check("continues releasing the other surfaces when a native release fails", () => {
  let releases = ref(0)
  let transport = install(~releaseBuffer=_ => {
    releases := releases.contents + 1
    if releases.contents == 1 {
      JsError.throwWithMessage("Native buffer unavailable")
    }
  }, ())
  let failures = ref(0)
  let stop = Host.connectSurfaces(
    (_, _) => (),
    (_, _, _, _) => (),
    () => failures := failures.contents + 1,
  )
  deliverBuffer(transport.target, makeBuffer(5760000))
  deliverBuffer(~surface="alerts", transport.target, makeBuffer(5760000))
  stop()
  equal(releases.contents, 2)
  equal(failures.contents, 1)
  equal(transport.removed.contents, 2)
})

check("releases a rejected replacement without invalidating the last accepted buffer", () => {
  let released = []
  let transport = install(~releaseBuffer=buffer => released->Array.push(buffer), ())
  let failures = ref(0)
  let first = makeBuffer(5760000)
  let rejected = makeBuffer(5760000)
  let stop = Host.connectSurfaces(
    (_, buffer) => {
      if buffer === rejected {
        JsError.throwWithMessage("Cannot acquire replacement")
      }
    },
    (_, _, _, _) => (),
    () => failures := failures.contents + 1,
  )
  deliverBuffer(transport.target, first)
  deliverBuffer(transport.target, rejected)
  equal(failures.contents, 1)
  equal(released->Array.length, 1)
  equal(at(released, 0) === rejected, true)
  stop()
  equal(released->Array.length, 2)
  equal(at(released, 1) === first, true)
})

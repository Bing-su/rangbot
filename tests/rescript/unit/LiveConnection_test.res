module Connection = LiveConnection
module Router = EncounterRouter
module Input = CombatInputFixture
module Diagnostic = DiagnosticRecord
module Recording = ReplayRecording

type target
type event
type listener = event => unit
type timerOptions = {toFake: array<string>}
type diagnostic = (Diagnostic.kind, option<string>)
type frame = (Connection.frame, Connection.input)
type live = {
  connection: Connection.t,
  context: ref<unit => Recording.context>,
  language: ref<string>,
  languageRequests: ref<int>,
  diagnostics: array<diagnostic>,
  connected: ref<int>,
  cleared: ref<int>,
  frames: array<frame>,
  posted: array<string>,
  stop: unit => unit,
  subscribe: unit => unit => unit,
  send: unknown => unit,
}
type started = {sourceId: string, logLanguage: Null.t<string>}
type rejection = {detail: string}
type spy
type getter<'value> = {get: unit => 'value, enumerable: bool}
type envelope = {sourceId: string, sequence: float}

@module("virtual:rangbot-build") external revision: string = "buildRevision"
@module("$project/tests/fixtures/input-started.json") external started: array<started> = "default"
@module("$project/tests/fixtures/spike-counts.json") external detected: unknown = "default"
@module("$project/tests/fixtures/spike-counts-undetected.json")
external undetected: unknown = "default"
@module("$project/tests/fixtures/input-config-errors.json")
external configErrors: {"invalidRegex": {"expected": rejection}} = "default"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"
@module("vite-plus/test") @scope("vi") external stub: (string, 'value) => unit = "stubGlobal"
@module("vite-plus/test") @scope("vi") external restore: unit => unit = "unstubAllGlobals"
@module("vite-plus/test") @scope("vi") external clearTimers: unit => unit = "clearAllTimers"
@module("vite-plus/test") @scope("vi") external fakeTimers: timerOptions => unit = "useFakeTimers"
@module("vite-plus/test") @scope("vi") external realTimers: unit => unit = "useRealTimers"
@module("vite-plus/test") @scope("vi") external advance: int => unit = "advanceTimersByTime"
@module("vite-plus/test") @scope("vi") external timerCount: unit => int = "getTimerCount"
@module("vite-plus/test") @scope("vi") external spyOn: (Router.api, string) => spy = "spyOn"
@module("vite-plus/test") @scope("vi") external restoreMocks: unit => unit = "restoreAllMocks"
@get external calls: spy => {"calls": array<unknown>} = "mock"
@new external target: unit => target = "EventTarget"
@new external message: (string, {"data": unknown}) => event = "MessageEvent"
@send external add: (target, string, listener) => unit = "addEventListener"
@send external remove: (target, string, listener) => unit = "removeEventListener"
@send external dispatch: (target, event) => bool = "dispatchEvent"
@send external strictly: (Vitest.matcher, 'expected) => unit = "toStrictEqual"
@val @scope("Object")
external withEncounter: ({"id": string}, string, getter<unknown>) => Router.route = "defineProperty"
@val @scope("Object") external addEnvelope: (dict<unit>, unknown, envelope) => unknown = "assign"
@val @scope("JSON") external parse: string => unknown = "parse"
external contentValues: RuleTask.values => ContentRuntime.values = "%identity"

let test = Vitest.verify
let equal = LogTest.equal
let partial = EncounterScenario.partial
let raw = Replay.raw
let send = (live, input) => live.send(raw(input))
let unknownContext = (): Recording.context => {logLanguage: "unknown"}
let availableRoutes = () => EncounterRegistry.routes(EncounterRegistry.registry)
let session = live => live.connection.state->Option.getOrThrow
let current = live => session(live).session
let recorded = live => live.connection.recordingSnapshot()->Option.getOrThrow
let recordedInputs = live => recorded(live).inputs
let acceptedFrames = live => live.frames->Array.map(((frame, _)) => frame)
let latest = items => items->Array.get(items->Array.length - 1)->Option.getOrThrow
let lastKind = live => {
  let (kind, _) = latest(live.diagnostics)
  kind
}
let diagnosticSeen = (live, kind) => live.diagnostics->Array.some(((item, _)) => item == kind)
let start = (live, ~sourceId="live", ()) =>
  send(live, {"kind": "inputStarted", "sourceId": sourceId})
let tick = (live, sequence, ~sourceId="live", ~at=?, ()) =>
  send(
    live,
    {
      "kind": "tick",
      "sequence": sequence,
      "sourceId": sourceId,
      "elapsedMs": at->Option.getOr(sequence),
    },
  )
let lost = (live, sequence, elapsedMs) =>
  send(
    live,
    {"kind": "sourceLost", "sourceId": "live", "sequence": sequence, "elapsedMs": elapsedMs},
  )
let heartbeat = live => send(live, {"kind": "spikeCounts", "live": 1, "imported": 0})
let zone = (live, sequence, zoneId, ~sourceId="live", ~at=0.0, ()) =>
  send(
    live,
    {
      "kind": "zoneSnapshot",
      "sourceId": sourceId,
      "sequence": sequence,
      "elapsedMs": at,
      "zoneId": zoneId,
    },
  )
let log = (live, sequence, at, body, ~sourceId="live", ()) =>
  send(
    live,
    {
      "kind": "log",
      "sourceId": sourceId,
      "sequence": sequence,
      "elapsedMs": at,
      "imported": false,
      "line": Input.log(sequence, at, body).line,
    },
  )
let replyTo = (live, requestId, sequence, at, sampledAtMs) =>
  send(
    live,
    {
      "kind": "positionQueryResult",
      "sourceId": "live",
      "sequence": sequence,
      "elapsedMs": at,
      "requestId": requestId,
      "result": {
        "kind": "positions",
        "positions": [{"actorId": "10FF0001", "sampledAtMs": sampledAtMs, "x": 1, "y": 2}],
      },
    },
  )

let reply = (live, sequence, at, sampledAtMs) => replyTo(live, "2:0", sequence, at, sampledAtMs)

let setup = (~encounters=[], ~onFrame=() => (), ()): live => {
  fakeTimers({toFake: ["setInterval", "clearInterval", "performance"]})
  let target = target()
  let posted = []
  stub(
    "chrome",
    {
      "webview": {
        "addEventListener": (name, listener) => target->add(name, listener),
        "removeEventListener": (name, listener) => target->remove(name, listener),
        "postMessage": message => posted->Array.push(message),
      },
    },
  )
  let context = ref(unknownContext)
  let language = ref("en")
  let languageRequests = ref(0)
  let diagnostics = []
  let connected = ref(0)
  let cleared = ref(0)
  let frames = []
  let connection = Connection.createLiveConnection()
  let subscribe = () =>
    connection.start({
      encounters: () => encounters,
      context: () => context.contents(),
      contentLanguage: () => {
        languageRequests := languageRequests.contents + 1
        language.contents
      },
      diagnostic: (kind, detail) => diagnostics->Array.push((kind, detail)),
      connected: () => connected := connected.contents + 1,
      cleared: () => cleared := cleared.contents + 1,
      frame: (frame, input) => {
        frames->Array.push((frame, input))
        onFrame()
      },
    })
  let stop = subscribe()
  let send = data => target->dispatch(message("message", {"data": data}))->ignore
  {
    connection,
    context,
    language,
    languageRequests,
    diagnostics,
    connected,
    cleared,
    frames,
    posted,
    stop,
    subscribe,
    send,
  }
}
let expectStatus = (live, status: Connection.recordingStatus) =>
  equal(live.connection.recording.status, status)
let arm = live => live.connection.recordNextSession()
let openRecording = live => {
  arm(live)
  start(live, ())
  tick(live, 1.0, ())
}
let route = (id, encounter): Router.route => {id, encounter: raw(encounter)}
let queryRoute = (id, ~warning=false, ()) => {
  let rule = {
    "id": "query",
    "scope": "territory",
    "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": "query"}},
    "request": () => {"actorIds": ["10FF0001"], "maxAgeMs": 10, "timeoutMs": 1000},
  }
  let rules = warning
    ? [
        raw({
          "id": "position",
          "scope": rule["scope"],
          "on": rule["on"],
          "request": rule["request"],
          "alert": {"messageKey": "queried"},
        }),
      ]
    : [raw(rule)]
  route(id, {"zoneId": "123", "encounterLogRules": rules})
}

afterEach(() => {
  clearTimers()
  realTimers()
  restore()
  restoreMocks()
})

test("leaves encounter definitions unloaded without a live input bridge", () => {
  stub("chrome", None)
  let reads = ref(0)
  let connection = Connection.createLiveConnection()
  let stop = connection.start({
    encounters: () => {
      reads := reads.contents + 1
      []
    },
    context: unknownContext,
    contentLanguage: () => "en",
    diagnostic: (_, _) => (),
    connected: () => (),
    cleared: () => (),
    frame: (_, _) => (),
  })
  stop()
  equal(reads.contents, 0)
})

test(
  "stops before recording inputs under a different content language while live input continues",
  () => {
    let live = setup()
    openRecording(live)
    live.language := "ko"
    tick(live, 2.0, ())
    expectStatus(live, Stopped)
    partial(recorded(live), {"contentLanguage": "en", "inputs": [{"sequence": 1}]})
    equal(live.frames->Array.length, 2)
    live.language := "en"
    tick(live, 3.0, ())
    equal(recordedInputs(live)->Array.length, 1)
    live.stop()
  },
)

test("rejects invalid recording language without failing live input", () => {
  let live = setup()
  live.language := ""
  openRecording(live)
  expectStatus(live, InvalidInput)
  equal(live.connection.recordingSnapshot(), None)
  equal(live.connection.failed, false)
  equal(live.frames->Array.length, 1)
  live.stop()
})

test(
  "discards retained inputs and cancels a pending recording without resetting live input",
  () => {
    let live = setup()
    openRecording(live)
    arm(live)
    live.connection.discardRecording()
    equal(live.connection.recording, {"status": "idle", "bytes": 0})
    equal(live.connection.recordingSnapshot(), None)
    tick(live, 2.0, ())
    equal(live.frames->Array.length, 2)
    start(live, ~sourceId="next", ())
    tick(live, 1.0, ~sourceId="next", ())
    equal(live.connection.recordingSnapshot(), None)
    live.stop()
  },
)

test("defaults off and arms a mid-session request for the next source only", () => {
  let live = setup()
  start(live, ())
  tick(live, 1.0, ())
  equal(live.connection.recordingSnapshot(), None)
  equal(live.languageRequests.contents, 0)
  arm(live)
  tick(live, 2.0, ())
  partial(live.connection.recording, {"status": "armed", "bytes": 0})
  live.language := "ko"
  start(live, ~sourceId="next", ())
  tick(live, 1.0, ~sourceId="next", ())
  partial(
    recorded(live),
    {
      "revision": revision,
      "contentLanguage": "ko",
      "sourceId": "next",
      "inputs": [{"sequence": 1, "sourceId": "next", "kind": "tick"}],
    },
  )
  live.stop()
  expectStatus(live, Stopped)
})

[
  ("context", live => live.connection.setContext({logLanguage: "ko"})),
  ("source", live => start(live, ~sourceId="next", ())),
  ("lost", live => lost(live, 2.0, 2.0)),
  ("stop", live => live.connection.stopRecording()),
  ("unsubscribe", live => live.stop()),
]->Array.forEach(((reason, end)) =>
  test("closes recording on " ++ reason ++ " without collecting a later context or source", () => {
    let live = setup()
    openRecording(live)
    end(live)
    tick(live, 3.0, ~sourceId=reason == "source" ? "next" : "live", ())
    expectStatus(live, Stopped)
    equal(
      recordedInputs(live)->Array.map(item => item.kind),
      reason == "lost" ? ["tick", "sourceLost"] : ["tick"],
    )
    live.stop()
  })
)

[
  ("timeout", _ => advance(3500)),
  (
    "invalid",
    live => send(live, {"kind": "tick", "sourceId": "live", "sequence": "invalid", "elapsedMs": 2}),
  ),
]->Array.forEach(((reason, fail)) =>
  test("preserves the recorded prefix after connection failure: " ++ reason, () => {
    let live = setup()
    openRecording(live)
    fail(live)
    tick(live, 3.0, ())
    equal(live.connection.failed, true)
    expectStatus(live, Stopped)
    equal(recordedInputs(live)->Array.length, 1)
    live.stop()
  })
)

test("keeps recording through an equivalent context update and ignores foreign sources", () => {
  let live = setup()
  openRecording(live)
  live.connection.setContext({options: dict{}, logLanguage: "unknown"})
  tick(live, 2.0, ~sourceId="other", ())
  tick(live, 2.0, ())
  expectStatus(live, Recording)
  equal(recordedInputs(live)->Array.length, 2)
  live.stop()
})

type reminderContext = {event: ActionExecutions.fields}

[
  (true, 100.0, true),
  (false, 100.0, true),
  (true, 0.0, true),
  (false, 0.0, true),
  (false, 100.0, false),
]->Array.forEach(((boundaryFirst, delay, accepted)) => {
  let order = boundaryFirst ? "before" : "after"
  let status = accepted ? "accepted" : "rejected"
  test(
    `replays a ${Float.toString(delay)}ms reminder with the ${status} boundary ${order} it`,
    () => {
      let reminder = raw({
        "id": "reminder",
        "scope": "territory",
        "on": {"eventKind": "ActionExecution", "match": {"abilityId": ["1234", "1235"]}},
        "delayMs": ({event}: reminderContext) => event.abilityId == "1235" ? delay : 100.0,
        "task": {"policy": "keepPending", "cancelOn": {"triggerId": "restart"}},
        "alert": {"messageKey": "due"},
      })
      let restart = raw({
        "id": "restart",
        "condition": _ => accepted,
        "scope": "territory",
        "on": {"eventKind": "ActionExecution", "match": {"abilityId": "1235"}},
      })
      let rules = boundaryFirst ? [restart, reminder] : [reminder, restart]
      let encounters = [route("round", {"zoneId": "123", "encounterLogRules": rules})]
      let live = setup(~encounters, ())
      arm(live)
      start(live, ())
      zone(live, 1.0, "123", ())
      let boss: Input.actor = {id: "40000001", name: "Boss"}
      let (first, late) = Input.twoTargetRows("1235", boss, "42")
      log(live, 2.0, 10.0, Input.action("1234", boss, None), ())
      log(live, 3.0, 110.0, first, ())
      tick(live, 4.0, ~at=110.0, ())
      log(live, 5.0, 120.0, late, ())
      if accepted && delay > 0.0 {
        log(live, 6.0, 130.0, Input.action("1234", boss, None), ())
      } else {
        tick(live, 6.0, ~at=130.0, ())
      }
      tick(live, 7.0, ~at=210.0, ())
      tick(live, 8.0, ~at=240.0, ())
      live.connection.stopRecording()
      let replayed = Replay.runRecording(encounters, raw(recorded(live)))
      replayed.frames->Vitest.expect->strictly(acceptedFrames(live))
      let alerts = replayed.frames->Array.flatMap(frame => frame.state.session.alerts)
      let expectedSequence = !accepted ? 4.0 : delay == 0.0 ? 3.0 : 7.0
      let emitted =
        replayed.frames->Array.filter(frame => frame.state.session.alerts->Array.length > 0)
      equal(emitted->Array.map(frame => frame.input.sequence), [expectedSequence])
      partial(alerts, [{"messageKey": "due", "dueMs": accepted ? 110.0 +. delay : 110.0}])
      equal(alerts->Array.length, 1)
      live.stop()
    },
  )
})

test("replaces a pending position query at a restart and rejects its stale reply in replay", () => {
  let query = raw({
    "id": "observe",
    "scope": "territory",
    "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": ["query", "restart"]}},
    "task": {"policy": "keepPending", "cancelOn": {"triggerId": "restart"}},
    "request": () => {"actorIds": ["10FF0001"], "maxAgeMs": 10, "timeoutMs": 1000},
    "alert": {"messageKey": "queried"},
  })
  let restart = raw({
    "id": "restart",
    "scope": "territory",
    "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": "restart"}},
  })
  let encounters = [route("query", {"zoneId": "123", "encounterLogRules": [query, restart]})]
  let live = setup(~encounters, ())
  arm(live)
  start(live, ())
  zone(live, 1.0, "123", ())
  log(live, 2.0, 1.0, "ChatLog 00:0038::query", ())
  log(live, 3.0, 10.0, "ChatLog 00:0038::restart", ())
  equal(live.posted->Array.includes("rangbot:cancel-position-query:live|2:0"), true)
  equal(live.posted->Array.includes("rangbot:query-positions:live|3|3:0|10|1010|0||10FF0001"), true)
  replyTo(live, "2:0", 4.0, 12.0, 12.0)
  replyTo(live, "3:0", 5.0, 14.0, 14.0)
  live.connection.stopRecording()
  let recording = recorded(live)
  let replayed = Replay.runRecording(encounters, raw(recording))
  replayed.frames->Vitest.expect->strictly(acceptedFrames(live))
  partial(
    replayed.frames->Array.flatMap(frame => frame.state.session.alerts),
    [{"messageKey": "queried", "dueMs": 14}],
  )
  let inputs = Replay.recordedInputs((recording :> Replay.inputs))
  let beforeRestart = replayed.frames->Array.get(1)->Option.getOrThrow
  let resumed = inputs.step(beforeRestart.state, 2)
  resumed->Vitest.expect->strictly(replayed.frames->Array.get(2)->Option.getOrThrow)
  live.stop()
})

test("replays actual host records and query replies through the same router", () => {
  let encounters = [queryRoute("query", ~warning=true, ())]
  let live = setup(~encounters, ())
  arm(live)
  start(live, ())
  zone(live, 1.0, "123", ())
  log(live, 2.0, 1.0, "ChatLog 00:0038::query", ())
  reply(live, 3.0, 2.0, 2.0)
  live.connection.stopRecording()
  let replayed = Replay.runRecording(encounters, raw(recorded(live)))
  replayed.frames->Vitest.expect->strictly(acceptedFrames(live))
  partial(
    replayed.current.session.alerts,
    [{"contentId": "query", "messageKey": "queried", "dueMs": 2}],
  )
  live.stop()
})

[
  ("zone", live => log(live, 4.0, 30.0, "Territory 01:456:Other", ())),
  ("timeout", live => tick(live, 4.0, ~at=1002.0, ())),
  ("stop", live => live.stop()),
  ("replacement source", live => start(live, ~sourceId="next", ())),
  ("accepted", live => reply(live, 4.0, 30.0, 30.0)),
]->Array.forEach(((end, finish)) =>
  test("cancels host acquisition from a secondary encounter on " ++ end, () => {
    let live = setup(~encounters=[route("first", {"zoneId": "123"}), queryRoute("second", ())], ())
    start(live, ())
    zone(live, 1.0, "123", ())
    log(live, 2.0, 1.0, "ChatLog 00:0038::query", ())
    let query = "rangbot:query-positions:live|2|2:0|10|1001|0||10FF0001"
    let cancel = "rangbot:cancel-position-query:live|2:0"
    equal(live.posted->Array.includes(query), true)
    reply(live, 3.0, 20.0, 1.0)
    equal(live.posted->Array.includes(cancel), false)
    equal(
      live.posted->Array.filter(message => message->String.startsWith("rangbot:query-positions:")),
      [query],
    )
    finish(live)
    equal(live.posted->Array.includes(cancel), true)
  })
)

test("keeps the host subscription and ordinary triggers after a timeline fault", () => {
  let timeline = `timeline 2 "Fault" {
      start GameLog code="0038" line=start
      phase fight {
        step one { enter GameLog code="0038" line=start; }
        step two { enter GameLog code="0038" line=collision from="fight/one"; }
        step three { enter GameLog code="0038" line=collision from="fight/one"; }
      }
    }`
  let fault = route(
    "fault",
    {
      "zoneId": "123",
      "timeline": timeline,
      "encounterLogRules": [
        {
          "id": "ordinary",
          "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": "collision"}},
          "alert": {"messageKey": "ordinary"},
        },
      ],
    },
  )
  let live = setup(~encounters=[fault], ())
  start(live, ())
  zone(live, 1.0, "123", ())
  log(live, 2.0, 1.0, "ChatLog 00:0038::start", ())
  let subscriptions = live.posted->Array.length
  log(live, 3.0, 2.0, "ChatLog 00:0038::collision", ())
  heartbeat(live)
  equal(live.connection.failed, false)
  partial(current(live).structured, {"frame": {"timelineError": {"kind": "ambiguous"}}})
  partial(current(live).alerts, [{"messageKey": "ordinary"}])
  equal(live.posted->Array.length, subscriptions)
  equal(diagnosticSeen(live, InputError), false)
})

test("prepares once across acknowledgement and recovery while reading the latest context", () => {
  let prepare = spyOn(Router.router, "prepare")
  let live = setup()
  live.context := (() => {logLanguage: "ko"})
  start(live, ())
  lost(live, 1.0, 0.0)
  heartbeat(live)
  start(live, ~sourceId="new", ())
  equal(calls(prepare)["calls"]->Array.length, 1)
  equal(current(live).context.logLanguage, "ko")
  equal(session(live).sourceId, "new")
})

test("starts input and routes records while ignoring foreign sources", () => {
  let live = setup()
  equal(live.posted->Array.includes("rangbot:start:[]"), true)
  start(live, ())
  tick(live, 1.0, ())
  let revision = live.connection.revision
  tick(live, 2.0, ~sourceId="other", ())
  equal(live.connected.contents, 1)
  equal(live.frames->Array.length, 1)
  equal(current(live).sequence, Some(1.0))
  equal(live.connection.revision, revision)
  equal(live.connection.observed.processedThrough, Some(1.0))
})

test("keeps a lost source closed and reports recovery only after new game evidence", () => {
  let live = setup()
  start(live, ())
  lost(live, 1.0, 0.0)
  let revision = live.connection.revision
  start(live, ())
  tick(live, 2.0, ())
  equal(live.connection.revision, revision)
  partial(
    live.connection.observed,
    {"disconnected": true, "lostSource": "live", "recovered": false},
  )
  equal(live.connection.status, ConnectionPolicy.Lost)
  start(live, ~sourceId="new", ())
  tick(live, 1.0, ~sourceId="new", ())
  equal(live.connection.status, ConnectionPolicy.Waiting)
  equal(live.connection.observed.recovered, false)
  zone(live, 2.0, "86", ~sourceId="new", ~at=2.0, ())
  log(live, 3.0, 3.0, "261 105:Change:40000001:PosX:1", ~sourceId="new", ())
  equal(live.connection.status, ConnectionPolicy.Ready)
  partial(live.connection.observed, {"recovered": true, "inputSequence": 3})
})

test("reports the encounter and cause when preparing live input fails", () => {
  let available = ref(false)
  let entry = withEncounter(
    {"id": "lazy-content"},
    "encounter",
    {
      enumerable: true,
      get: () => {
        if !available.contents {
          JsError.throwWithMessage("Encounter trigger IDs must be nonempty and unique")
        }
        raw({"zoneId": "86"})
      },
    },
  )
  let live = setup(~encounters=[entry], ())
  equal(live.connection.failed, true)
  let (kind, detail) = latest(live.diagnostics)
  equal(kind, Diagnostic.InputPreparationError)
  equal(
    detail->Option.mapOr(false, text =>
      /lazy-content.*Encounter trigger IDs must be nonempty and unique/->RegExp.test(text)
    ),
    true,
  )
  equal(diagnosticSeen(live, InputError), false)
  equal(live.posted, [])
  advance(3000)
  heartbeat(live)
  let (kind, detail) = latest(live.diagnostics)
  equal(kind, Diagnostic.InputPreparationError)
  equal(detail->Option.mapOr(false, text => text->String.includes("lazy-content")), true)
  equal(live.posted, [])
  available := true
  advance(3000)
  heartbeat(live)
  equal(live.posted->Array.length, 1)
  start(live, ())
  equal(live.connection.failed, false)
  live.stop()
})

test("clears on malformed input and retries on a heartbeat after cooldown", () => {
  let live = setup()
  start(live, ())
  send(live, {"kind": "tick", "sourceId": "live", "sequence": "invalid"})
  equal(live.connection.failed, true)
  equal(live.connection.state, None)
  equal(live.cleared.contents, 1)
  heartbeat(live)
  equal(live.posted->Array.length, 1)
  advance(3000)
  heartbeat(live)
  heartbeat(live)
  equal(live.posted->Array.length, 2)
  equal(lastKind(live), Diagnostic.Reconnecting)
})

test("preserves host filter failures across startup retries", () => {
  let live = setup()
  let rejection = configErrors["invalidRegex"]["expected"]
  send(live, rejection)
  advance(3500)
  heartbeat(live)
  send(live, rejection)
  equal(
    live.diagnostics,
    [
      (Diagnostic.Connecting, None),
      (Diagnostic.InputPreparationError, Some(rejection.detail)),
      (Diagnostic.Reconnecting, None),
      (Diagnostic.InputPreparationError, Some(rejection.detail)),
    ],
  )
  equal(live.connection.failed, true)
  advance(3500)
  heartbeat(live)
  start(live, ())
  equal(live.connection.failed, false)
})

test("rejects out-of-order records and retains the rejected sequence", () => {
  let live = setup()
  start(live, ())
  tick(live, 1.0, ())
  tick(live, 1.0, ())
  equal(live.connection.state, None)
  equal(live.connection.observed.rejectedSequence, Some(1.0))
  equal(lastKind(live), Diagnostic.InputError)
})

test("passes a sequence gap through the shared router as a discontinuity", () => {
  let live = setup()
  start(live, ())
  tick(live, 1.0, ())
  tick(live, 3.0, ())
  let (frame, input) = latest(live.frames)
  partial(frame, {"outcome": "discontinuity"})
  partial(input, {"sequence": 3})
  equal(live.connection.observed.processedThrough, None)
  equal(live.connection.failed, false)
})

test("times out a pending start and an inactive connection, then recovers", () => {
  let live = setup()
  advance(3250)
  equal(lastKind(live), Diagnostic.Timeout)
  heartbeat(live)
  start(live, ())
  equal(live.connection.failed, false)
  advance(3250)
  equal(live.connection.state, None)
  equal(live.cleared.contents, 2)
  heartbeat(live)
  equal(lastKind(live), Diagnostic.Reconnecting)
})

test("updates context without restarting the connection", () => {
  let live = setup()
  live.connection.setContext({logLanguage: "ko"})
  start(live, ())
  live.connection.setContext({logLanguage: "ko", options: dict{"strategy": "left"}})
  partial(current(live).context, {"logLanguage": "ko", "options": {"strategy": "left"}})
  equal(live.posted->Array.length, 1)
})

test("removes subscriptions and the watchdog on disposal", () => {
  let live = setup()
  start(live, ())
  live.stop()
  tick(live, 1.0, ())
  heartbeat(live)
  advance(10_000)
  equal(live.frames, [])
  equal(live.connection.counts, None)
  equal(lastKind(live), Diagnostic.Connected)
  equal(live.posted->Array.length, 1)
  equal(timerCount(), 0)
})

type acquisition = {
  at: float,
  replyAt: float,
  actorId: string,
  x: float,
  y: float,
  heading: float,
}
type scenario = {
  id: string,
  zoneId: string,
  key: string,
  dueMs: float,
  en: string,
  ko: string,
  before: array<(float, string)>,
  after: array<(float, string)>,
  query?: acquisition,
}

let recordingAction = (id, boss, name) => {
  let fields = Input.action(id, {id: "40FF0001", name: boss}, None)->String.split("|")
  fields->Array.setUnsafe(5, name)
  fields->Array.setUnsafe(6, "E0000000")
  fields->Array.setUnsafe(7, "")
  fields->Array.setUnsafe(47, "0")
  fields->Array.setUnsafe(48, "")
  fields->Array.join("|")
}

let scenarios: array<scenario> = [
  {
    id: "dt-raid-r8n",
    zoneId: "4EE",
    key: "inDirection",
    dueMs: 2900.0,
    en: "In N",
    ko: "북 안",
    before: [
      (
        100.0,
        "StartsCasting 14:40FF0001:Howling Blade:A96D:Wolves' Reign:E0000000::1.50:100:100:0:0",
      ),
    ],
    query: {at: 2800.0, replyAt: 2900.0, actorId: "40FF0001", x: 100.0, y: 85.0, heading: 0.0},
    after: [],
  },
  {
    id: "dt-alliance-windurst-third-walk",
    zoneId: "558",
    key: "global.counterclockwise",
    dueMs: 700.0,
    en: "Counter-Clockwise",
    ko: "반시계방향",
    before: [
      (
        100.0,
        "StatusAdd 1A:A12:Transfiguration:10.00:40FF0001:Promathia:10FF0001:Private Player:00:50000:50000",
      ),
    ],
    query: {at: 600.0, replyAt: 650.0, actorId: "10FF0001", x: -808.0, y: -826.0, heading: 0.0},
    after: [
      (
        700.0,
        "StartsCasting 14:40FF0002:Empty Thinker:C4B1:Winds of Promyvion:E0000000::1.50:-808:-826:0:0",
      ),
    ],
  },
  {
    id: "dt-raid-r11s",
    zoneId: "52D",
    key: "fourWayBehind",
    dueMs: 300.0,
    en: "Intercardinal Line Stack, Get behind",
    ko: "대각선 쉐어, 뒤로 가기",
    before: [
      (100.0, recordingAction("B452", "The Tyrant", "Ecliptic Stampede")),
      // The source omits the portal name.
      (200.0, "Tether 23:40FF0010::10FF0001:Private Player:0000:0000:0039:00000000:0000:0000"),
      (
        300.0,
        "StartsCasting 14:40FF0001:The Tyrant:B45A:Four-way Fireball:E0000000::1.50:100:100:0:0",
      ),
    ],
    after: [],
  },
  {
    id: "dt-raid-r12s",
    zoneId: "52F",
    key: "idyllicFireEarthTowerLater",
    dueMs: 200.0,
    en: "Soak Fire/Earth Meteor (later)",
    ko: "불/땅 메테오 밟기 (나중에)",
    before: [
      (100.0, recordingAction("B4F2", "Lindwurm", "Meteor")),
      (
        200.0,
        "StatusAdd 1A:1044:Light Resistance Down II:10.00:40FF0001:Lindwurm:10FF0001:Private Player:00:50000:50000",
      ),
    ],
    after: [],
  },
]

let replyToAcquisition = (live, send, query: acquisition) => {
  send(raw({"kind": "tick", "elapsedMs": query.at}))
  let (frame, _) = latest(live.frames)
  let request = frame.state
  let requestId = request.session.positionRequests->Array.get(0)->Option.getOrThrow
  let reply = (elapsedMs, x, y, heading, sampledAtMs) =>
    send(
      raw({
        "kind": "positionQueryResult",
        "elapsedMs": elapsedMs,
        "requestId": requestId.requestId,
        "result": {
          "kind": "positions",
          "positions": [
            {
              "actorId": query.actorId,
              "x": x,
              "y": y,
              "heading": heading,
              "sampledAtMs": sampledAtMs,
            },
          ],
        },
      }),
    )
  reply(query.at +. 25.0, 0.0, 0.0, 1.0, 0.0)
  reply(query.replyAt, query.x, query.y, query.heading, query.replyAt)
}

let captureScenario = (scenario, language) => {
  let live = setup(~encounters=availableRoutes(), ())
  let sourceId = "private-recording-source"
  live.language := language
  arm(live)
  start(live, ~sourceId, ())
  expectStatus(live, Recording)
  let sequence = ref(0.0)
  let send = input => {
    sequence := sequence.contents +. 1.0
    live.send(addEnvelope(dict{}, input, {sourceId, sequence: sequence.contents}))
  }
  let logs = rows =>
    rows->Array.forEach(((elapsedMs, body)) =>
      send(
        raw({
          "kind": "log",
          "elapsedMs": elapsedMs,
          "imported": false,
          "line": body->String.includes("|") ? body : "[12:00:00.000] " ++ body,
        }),
      )
    )
  send(raw({"kind": "zoneSnapshot", "elapsedMs": 0, "zoneId": scenario.zoneId}))
  send(
    raw({
      "kind": "playerSnapshot",
      "elapsedMs": 0,
      "playerId": "10FF0001",
      "playerName": "Private Player",
      "job": 24,
    }),
  )
  logs(scenario.before)
  scenario.query->Option.forEach(replyToAcquisition(live, send, _))
  logs(scenario.after)
  live.connection.stopRecording()
  live.stop()
  live
}
let alerts = (frames: array<RoutedSession.stepResult>) =>
  frames->Array.flatMap(frame => frame.state.session.alerts)

scenarios->Array.forEach(scenario =>
  [("en", scenario.en), ("ko", scenario.ko)]->Array.forEach(((language, expected)) =>
    Vitest.verifyAsync(
      `captures and replays ${scenario.id} in ${language}`,
      async () => {
        let live = captureScenario(scenario, language)
        let recording = recorded(live)
        let encounters = availableRoutes()
        let original = Replay.runRecording(encounters, raw(recording))
        let serialized = Recording.stringify(recording)
        let replayed = Replay.runRecording(encounters, parse(serialized))
        let warnings = alerts(replayed.frames)
        let entry =
          EncounterRegistry.registry
          ->Array.find(entry => entry.id == scenario.id)
          ->Option.getOrThrow
        let i18n = await ContentRuntime.createI18n(language, entry.catalogs)
        let selected = warnings->Array.filter(warning => warning.messageKey == scenario.key)
        let values =
          selected
          ->Array.get(0)
          ->Option.flatMap(warning => warning.values)
          ->Option.map(contentValues)
        equal(original.frames, acceptedFrames(live))
        equal(warnings, alerts(original.frames))
        partial(selected, [{"messageKey": scenario.key, "dueMs": scenario.dueMs}])
        partial(
          ContentRuntime.translate(i18n, scenario.key, Some({values: ?values})),
          {"text": expected},
        )
        equal(
          Router.router.timeline(replayed.current, None).upcoming,
          Router.router.timeline(original.current, None).upcoming,
        )
        equal(replayed.frames->Array.length, original.frames->Array.length)
        equal(serialized->String.includes("Private Player"), true)
        equal(replayed.current.session.contentFailures, [])
      },
    )
  )
)

external asText: HostClient.language => string = "%identity"
let automaticLanguage = live =>
  live.context :=
    (
      () => {
        logLanguage: live.connection.detectedLogLanguage->Option.mapOr("unknown", asText),
      }
    )
let observeLanguage = (live, locale, ~sourceId="live", ()) =>
  send(
    live,
    {
      "kind": "spikeCounts",
      "live": 0,
      "imported": 0,
      "gameLogLanguage": {"sourceId": sourceId, "locale": locale},
    },
  )

test("applies and clears host observations for the current connection", () => {
  let live = setup()
  automaticLanguage(live)
  start(live, ~sourceId="act-1", ())
  live.send(detected)
  equal(current(live).context.logLanguage, "ko")
  live.send(undetected)
  equal(current(live).context.logLanguage, "unknown")
  live.stop()
})

started->Array.forEach(message =>
  test(`applies the host start message for ${message.sourceId} before the first input`, () => {
    let live = setup()
    automaticLanguage(live)
    arm(live)
    send(live, message)
    tick(live, 1.0, ~sourceId=message.sourceId, ())
    equal(
      recorded(live).context.logLanguage,
      message.logLanguage->Null.toOption->Option.getOr("unknown"),
    )
    live.stop()
  })
)

test("replays late detection, loss and redetection at the exact live input boundaries", () => {
  let live = setup()
  automaticLanguage(live)
  openRecording(live)
  observeLanguage(live, Null.make("ko"), ())
  observeLanguage(live, Null.make("en"), ~sourceId="previous", ())
  tick(live, 2.0, ())
  observeLanguage(live, Null.null, ())
  tick(live, 3.0, ())
  observeLanguage(live, Null.make("ko"), ())
  observeLanguage(live, Null.make("ja"), ())
  tick(live, 4.0, ())
  tick(live, 5.0, ())
  expectStatus(live, Recording)
  let saved = Recording.stringify(recorded(live))
  equal(Recording.bytesIn(saved), live.connection.recording.bytes)
  let playback = Replay.runRecording([], parse(saved))
  equal(
    playback.frames->Array.map(frame => frame.state.session.context.logLanguage),
    ["unknown", "ko", "unknown", "ja", "ja"],
  )
  equal(playback.frames, acceptedFrames(live))
  lost(live, 6.0, 6.0)
  observeLanguage(live, Null.make("ko"), ())
  equal(live.connection.detectedLogLanguage, None)
  expectStatus(live, Stopped)
  live.stop()
})

test("publishes one snapshot after the accepted host update and ignores other sources", () => {
  let live = setup()
  let before = live.connection.getSnapshot()
  let changes = []
  let unsubscribe = live.connection.subscribe(() =>
    changes->Array.push(live.connection.getSnapshot())
  )
  start(live, ())
  equal(changes->Array.length, 1)
  equal(latest(changes) === live.connection.getSnapshot(), true)
  partial(
    live.connection.getSnapshot(),
    {"status": "waiting", "revision": 1, "state": {"sourceId": "live"}},
  )
  partial(before, {"status": "connecting", "revision": 0, "state": None})
  let connected = live.connection.getSnapshot()
  tick(live, 1.0, ~sourceId="ignored", ())
  equal(changes->Array.length, 1)
  equal(live.connection.getSnapshot() === connected, true)
  unsubscribe()
  tick(live, 1.0, ())
  equal(changes->Array.length, 1)
  equal(live.connection.getSnapshot().revision, 2.0)
  live.stop()
})

test("disposal clears host state and retires the previous cleanup", () => {
  let live = setup()
  start(live, ())
  heartbeat(live)
  live.stop()
  let snapshot = live.connection.getSnapshot()
  equal(snapshot.state, None)
  equal(snapshot.counts, None)
  equal(snapshot.canControlOverlays, false)
  equal(snapshot.observed.inputSource, None)
  equal(live.cleared.contents, 1)
  let stop = live.subscribe()
  arm(live)
  start(live, ~sourceId="next", ())
  live.stop()
  expectStatus(live, Recording)
  stop()
  expectStatus(live, Stopped)
})

test("replacing an active subscription leaves a single listener and watchdog", () => {
  let live = setup()
  let stop = live.subscribe()
  start(live, ())
  tick(live, 1.0, ())
  equal(live.connected.contents, 1)
  equal(live.frames->Array.length, 1)
  stop()
  equal(timerCount(), 0)
})

test("a frame callback can stop the connection without restoring the session", () => {
  let stop = ref(() => ())
  let live = setup(~onFrame=() => stop.contents(), ())
  stop := live.stop
  start(live, ())
  tick(live, 1.0, ())
  equal(live.frames->Array.length, 1)
  equal(live.connection.getSnapshot().state, None)
  equal(live.connection.observed.processedThrough, None)
  equal(timerCount(), 0)
})

test("duplicate starts cannot replace a live recording or reset its input sequence", () => {
  let live = setup()
  openRecording(live)
  let before = live.connection.getSnapshot()
  send(live, {"kind": "inputStarted", "sourceId": "live", "logLanguage": "ja"})
  equal(live.connection.getSnapshot() === before, true)
  equal(live.connected.contents, 1)
  tick(live, 2.0, ())
  expectStatus(live, Recording)
  equal(recordedInputs(live)->Array.map(event => event.sequence), [1.0, 2.0])
  live.stop()
})

test("late starts from replaced and lost sources cannot steal the next recording", () => {
  let live = setup()
  start(live, ())
  start(live, ~sourceId="second", ())
  send(live, {"kind": "sourceLost", "sourceId": "second", "sequence": 1, "elapsedMs": 1})
  arm(live)
  start(live, ())
  expectStatus(live, Armed)
  start(live, ~sourceId="third", ())
  tick(live, 1.0, ~sourceId="third", ())
  equal(recorded(live).sourceId, "third")
  equal(live.connected.contents, 3)
  live.stop()
})

test("malformed foreign input cannot disconnect the current recording or cancel its query", () => {
  let encounters = [queryRoute("query", ~warning=true, ())]
  let live = setup(~encounters, ())
  arm(live)
  start(live, ())
  zone(live, 1.0, "123", ())
  log(live, 2.0, 1.0, "ChatLog 00:0038::query", ())
  let snapshot = live.connection.getSnapshot()
  send(live, {"kind": "tick", "sourceId": "other", "sequence": "invalid"})
  send(
    live,
    {
      "kind": "positionQueryResult",
      "sourceId": "old",
      "sequence": 3,
      "elapsedMs": 2,
      "payload": "{",
    },
  )
  equal(live.connection.getSnapshot() === snapshot, true)
  equal(live.posted->Array.includes("rangbot:cancel-position-query:live|2:0"), false)
  reply(live, 3.0, 3.0, 3.0)
  live.connection.stopRecording()
  let replayed = Replay.runRecording(encounters, raw(recorded(live)))
  replayed.frames->Vitest.expect->strictly(acceptedFrames(live))
  partial(replayed.current.session.alerts, [{"messageKey": "queried", "dueMs": 3}])
  live.stop()
})

[
  ("missing source", Replay.raw({"kind": "tick", "sequence": 2, "elapsedMs": 2})),
  ("empty source", Replay.raw({"kind": "tick", "sourceId": "", "sequence": 2, "elapsedMs": 2})),
  (
    "invalid position payload from the current source",
    Replay.raw({
      "kind": "positionQueryResult",
      "sourceId": "live",
      "sequence": 2,
      "elapsedMs": 2,
      "payload": "{",
    }),
  ),
]->Array.forEach(((reason, input)) =>
  test("stops recording on malformed input with " ++ reason, () => {
    let live = setup()
    openRecording(live)
    live.send(input)
    equal(live.connection.failed, true)
    equal(lastKind(live), Diagnostic.InputError)
    expectStatus(live, Stopped)
    equal(recordedInputs(live)->Array.length, 1)
    live.stop()
  })
)

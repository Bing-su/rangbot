module Frame = SessionFrame
module Input = CombatInputFixture

type registration = {encounter: unknown}
type fixture
type envelope = {sourceId: string, sequence: float}
type getter<'value> = {get: unit => 'value, enumerable: bool, configurable: bool}
type getters = {
  session: getter<Frame.t>,
  frames: getter<array<Frame.t>>,
  alerts: getter<array<Frame.alert>>,
  failures: getter<array<Frame.contentFailure>>,
  changes: getter<array<Frame.alertChange>>,
  records: getter<array<ExecutionRecord.t>>,
}
type reply = {kind: string, elapsedMs: float, requestId: string, result: PositionQuery.reply}
type context = {logLanguage?: string, options?: dict<string>}
type request = RuleTask.issuedPosition

type driver = {
  session: Frame.t,
  frames: array<Frame.t>,
  alerts: array<Frame.alert>,
  failures: array<Frame.contentFailure>,
  changes: array<Frame.alertChange>,
  records: array<ExecutionRecord.t>,
  next: fixture => Frame.t,
  log: (float, string) => Frame.t,
  tick: float => Frame.t,
  request: option<Frame.t> => request,
  reply: (float, request, PositionQuery.reply) => Frame.t,
  upcoming: unit => array<TimelineUpcoming.previewRow>,
}
type methods = {
  next: fixture => Frame.t,
  log: (float, string) => Frame.t,
  tick: float => Frame.t,
  request: option<Frame.t> => request,
  reply: (float, request, PositionQuery.reply) => Frame.t,
  upcoming: unit => array<TimelineUpcoming.previewRow>,
}

external wire: 'value => fixture = "%identity"
@get external kind: fixture => option<string> = "kind"
@val @scope("Object") external ordered: (dict<unit>, envelope, fixture) => unknown = "assign"
@val @scope("Object")
external observation: (dict<unit>, envelope, {"imported": bool}, fixture) => unknown = "assign"
@val @scope("Object") external attach: (dict<unit>, getters) => driver = "defineProperties"
@val @scope("Object") external bind: (driver, methods) => driver = "assign"
@val @scope("JSON") external json: 'value => string = "stringify"
@val external text: 'value => string = "String"

let getter = get => {get, enumerable: true, configurable: true}
let collect = (frames, selector) => getter(() => frames->Array.flatMap(selector))
let recorded = frames => frames->Array.map(ExecutionRecord.executionRecord)
let send = (current, sourceId, input) => {
  let envelope = {
    sourceId,
    sequence: current.InputAdapter.session.sequence->Option.getOr(0.0) +. 1.0,
  }
  switch kind(input) {
  | Some("log" | "overlayEvent") => observation(Dict.make(), envelope, {"imported": false}, input)
  | _ => ordered(Dict.make(), envelope, input)
  }
}

let create = (registration, sourceId, language, options) => {
  let context: option<ReplayRecording.context> = Some({
    logLanguage: language->Option.getOr("en"),
    options: options->Option.getOr(Dict.make()),
  })
  let current = ref(InputAdapter.create(registration.encounter, sourceId, context))
  let frames = []
  let next = input => {
    let previous = current.contents
    let wire = send(previous, sourceId, input)
    let result = InputAdapter.step(previous, wire)
    if result.outcome == Discontinuity {
      let before = text(previous.session.sequence)
      let after = text(result.input.sequence)
      JsError.throwWithMessage(
        "Unexpected input sequence gap: " ++
        before ++
        " -> " ++
        after ++ "; use sourceLost to test connection loss",
      )
    }
    current := result.state
    frames->Array.push(result.state.session)
    result.state.session
  }
  let request = frame => {
    let requests = switch frame {
    | Some(frame) => frame.SessionFrame.positionRequests
    | None => frames->Array.flatMap(item => item.positionRequests)
    }
    switch requests {
    | [request] => request
    | _ =>
      let at = text(current.contents.session.elapsedMs)
      let issued = Int.toString(requests->Array.length)
      JsError.throwWithMessage(
        "Expected one position request at " ++
        at ++
        "ms; issued " ++
        issued ++
        "; pass its originating frame when multiple requests exist; execution " ++
        json(recorded(frames)),
      )
    }
  }
  let properties = {
    session: getter(() => current.contents.session),
    frames: getter(() => frames),
    alerts: collect(frames, frame => frame.alerts),
    failures: collect(frames, frame => frame.contentFailures),
    changes: collect(frames, frame => frame.alertChanges),
    records: getter(() => recorded(frames)),
  }
  let methods = {
    next,
    log: (elapsedMs, line) =>
      next(
        wire({"kind": "log", "elapsedMs": elapsedMs, "line": Input.log(0.0, elapsedMs, line).line}),
      ),
    tick: elapsedMs => next(wire({"kind": "tick", "elapsedMs": elapsedMs})),
    request,
    reply: (elapsedMs, request, result) =>
      next(
        wire(
          ({kind: "positionQueryResult", elapsedMs, requestId: request.requestId, result}: reply),
        ),
      ),
    upcoming: () => CombatSession.upcoming(current.contents.session, None),
  }
  bind(attach(Dict.make(), properties), methods)
}

type factory = (registration, string, option<string>, option<dict<string>>) => driver
let encounterDriver: factory = create

type run = (unknown, array<fixture>, option<string>, option<context>) => driver
let runEncounter: run = (encounter, inputs, sourceId, context) => {
  let context = context->Option.getOr(({}: context))
  let driver = create(
    {encounter: encounter},
    sourceId->Option.getOr("test"),
    context.logLanguage,
    context.options,
  )
  inputs->Array.forEach(input => driver.next(input)->ignore)
  driver
}

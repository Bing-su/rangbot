module Policy = ConnectionPolicy

type language = HostClient.language
type languageUpdate = HostClient.languageUpdate
type counts = HostClient.counts
type context = ReplayRecording.context
type route
type input = {kind: string, sourceId: string, sequence: float, elapsedMs: float}
type diagnosticKind = DiagnosticRecord.kind

type positionRequest
type query = {id: string}
type task = {query?: query}
type logRecord = {lineType: string}
type gameEvent = {@as("type") eventType: string}
type message = {event: gameEvent}
type worldState = WorldState.t
type session = {
  elapsedMs: float,
  sequence: option<float>,
  role: option<string>,
  world: worldState,
  context: context,
  logRuleTasks: array<task>,
  messages: array<message>,
  record?: logRecord,
  positionRequests: array<positionRequest>,
  zoneId: option<string>,
  cleared: bool,
  alerts: array<AlertPresentation.alert>,
  alertChanges: array<AlertPresentation.change>,
}
type activeContent = {session: session}
type timelineDiagnostic = {kind: string, id: string}
type prepared = {id: string, initialSession: session}
type state = {
  sourceId: string,
  sourceSession: session,
  session: session,
  entries: array<prepared>,
  sessions: array<activeContent>,
  selectedId: option<string>,
  clearedContentIds: array<string>,
  timelineDiagnostics: array<timelineDiagnostic>,
}
type frame = {state: state, outcome: string}

type observations = {
  disconnected: bool,
  firstProcessed: option<float>,
  inputSequence: option<float>,
  inputSource: option<string>,
  lostSource: option<string>,
  processedThrough: option<float>,
  recovered: bool,
  rejectedSequence: option<float>,
}
type recordingStatus =
  | @as("idle") Idle
  | @as("armed") Armed
  | ...ReplayRecording.status

type recording = {status: recordingStatus, bytes: float}
type snapshot = {
  status: Policy.status,
  recording: recording,
  state: option<state>,
  failed: bool,
  revision: float,
  detectedLogLanguage: option<language>,
  canControlOverlays: bool,
  counts: option<counts>,
  observed: observations,
}

type replay = ReplayRecording.recording
type options = {
  encounters: unit => array<route>,
  context: unit => context,
  contentLanguage: unit => string,
  diagnostic: (diagnosticKind, option<string>) => unit,
  connected: unit => unit,
  cleared: unit => unit,
  frame: (frame, input) => unit,
}
@send external reportKind: (options, diagnosticKind) => unit = "diagnostic"
@send external reportDetail: (options, diagnosticKind, string) => unit = "diagnostic"

type methods = {
  start: options => unit => unit,
  setContext: context => unit,
  recordNextSession: unit => unit,
  stopRecording: unit => unit,
  discardRecording: unit => unit,
  recordingSnapshot: unit => option<replay>,
  subscribe: (unit => unit) => unit => unit,
  getSnapshot: unit => snapshot,
}
type t = {...methods, ...snapshot}

type incoming
type started = {sourceId: string, logLanguage?: Nullable.t<language>}
type inputConfigError = {detail: string}
type chatFilter
type timer
type getter<'value> = {get: unit => 'value, enumerable: bool, configurable: bool}
type getters = {
  status: getter<Policy.status>,
  recording: getter<recording>,
  state: getter<option<state>>,
  failed: getter<bool>,
  revision: getter<float>,
  detectedLogLanguage: getter<option<language>>,
  canControlOverlays: getter<bool>,
  counts: getter<option<counts>>,
  observed: getter<observations>,
}
@val @scope("Object") external withGetters: (methods, getters) => t = "defineProperties"
@val @scope("Object") external withLogLanguage: (dict<unit>, context, context) => context = "assign"
@val @scope("performance") external now: unit => float = "now"
@val @scope("globalThis") external setInterval: (unit => unit, int) => timer = "setInterval"
@val @scope("globalThis") external clearInterval: timer => unit = "clearInterval"
@val external exceptionText: JsExn.t => string = "String"
@get external inputKind: incoming => option<string> = "kind"
external asStart: incoming => started = "%identity"
external asConfigError: incoming => inputConfigError = "%identity"
external asInput: incoming => input = "%identity"
@module("virtual:rangbot-build") external buildRevision: string = "buildRevision"
@module("es-toolkit") external sameContext: (context, context) => bool = "isEqual"
@module("../../engine/EncounterRouter.res.js") @scope("router")
external prepare: array<route> => array<prepared> = "prepare"
@module("../../engine/EncounterRouter.res.js") @scope("router")
external createPrepared: (array<prepared>, string, context) => state = "createPrepared"
@module("../../engine/EncounterRouter.res.js") @scope("router")
external setContext: (state, context) => state = "setContext"
@module("../../engine/EncounterRouter.res.js") @scope("router")
external step: (state, input) => frame = "step"
@module("../../engine/chat/ChatRules.res.js") @scope("chatRules")
external chatRules: array<session> => array<chatFilter> = "fromSessions"
external rawInput: input => unknown = "%identity"
@module("../../host/HostClient.res.js") @scope("hostClient")
external requestStart: array<chatFilter> => bool = "requestStart"
@module("../../host/HostClient.res.js") @scope("hostClient")
external requestPositions: (string, string, positionRequest) => unit = "requestPositions"
@module("../../host/HostClient.res.js") @scope("hostClient")
external cancelPositionQuery: (string, string) => unit = "cancelPositionQuery"
@module("../../host/HostClient.res.js") @scope("hostClient")
external listen: (counts => unit) => unit => unit = "listen"
@module("../../host/HostClient.res.js") @scope("hostClient")
external listenInput: (incoming => unit, unit => unit, unit => bool) => unit => unit = "listenInput"

let pendingQueries = (current: state) =>
  current.sessions->Array.flatMap(({session}) =>
    session.logRuleTasks->Array.filterMap(task => task.query->Option.map(query => query.id))
  )
let cancelPositionQueries = (previous: option<state>, current: option<state>) =>
  previous->Option.forEach(previous => {
    let pending = switch current {
    | Some(state) if state.sourceId == previous.sourceId => state->pendingQueries->Set.fromArray
    | _ => Set.make()
    }
    previous
    ->pendingQueries
    ->Array.forEach(id => {
      if !(pending->Set.has(id)) {
        cancelPositionQuery(previous.sourceId, id)
      }
    })
  })

let requestPositionUpdates = (previous: state, next: state) => {
  cancelPositionQueries(Some(previous), Some(next))
  next.session.zoneId->Option.forEach(zoneId =>
    next.session.positionRequests->Array.forEach(requestPositions(next.sourceId, zoneId, _))
  )
}

let gameLog = (record: logRecord) =>
  switch record.lineType {
  | "32" | "249" | "250" | "251" | "252" | "253" | "254" | "256" => false
  | _ => true
  }
let gameEvent = (message: message) =>
  switch message.event.eventType {
  | "LogLine" | "GameVersion" | "BroadcastMessage" | "ImportedLogLines" | "CombatData" => false
  | _ => true
  }

let initialObservations: observations = {
  disconnected: false,
  firstProcessed: None,
  inputSequence: None,
  inputSource: None,
  lostSource: None,
  processedThrough: None,
  recovered: false,
  rejectedSequence: None,
}
let getter = get => {get, enumerable: true, configurable: true}

let createLiveConnection = (): t => {
  let recorder: ref<option<ReplayRecording.recorder>> = ref(None)
  let requestedRecording = ref(false)
  let recordedLanguage = ref(None)
  let recording = ref({status: Idle, bytes: 0.0})
  let refreshRecording = () => {
    let active = recorder.contents
    recording := {
        status: requestedRecording.contents
          ? Armed
          : active->Option.map(item => (item.status :> recordingStatus))->Option.getOr(Idle),
        bytes: active->Option.map(item => item.bytes)->Option.getOr(0.0),
      }
  }
  let closeRecording = () => {
    recorder.contents->Option.forEach(item => item.stop())
    refreshRecording()
  }
  let beginRecording = (current: state, contentLanguage) => {
    closeRecording()
    if requestedRecording.contents {
      requestedRecording := false
      try {
        let language = contentLanguage()
        recordedLanguage := Some(language)
        recorder :=
          Some(
            ReplayRecording.createReplayRecorder({
              revision: buildRevision,
              contentLanguage: language,
              formatVersion: 1,
              encounterIds: current.entries->Array.map(item => item.id),
              sourceId: current.sourceId,
              context: current.sourceSession.context,
            }),
          )
        refreshRecording()
      } catch {
      | _ =>
        recorder := None
        recording := {status: InvalidInput, bytes: 0.0}
      }
    }
  }
  let state = ref(None)
  let detectedLogLanguage = ref(None)
  let failed = ref(false)
  let connectingSince = ref(None)
  let revision = ref(0.0)
  let counts = ref(None)
  let observed = ref(initialObservations)
  let status = () =>
    Policy.status({
      connectingSince: connectingSince.contents,
      failed: failed.contents,
      disconnected: observed.contents.disconnected,
      lostSource: observed.contents.lostSource,
      inputSource: observed.contents.inputSource,
      inputSequence: observed.contents.inputSequence,
      hasSession: state.contents->Option.isSome,
      hasHost: counts.contents->Option.isSome,
    })
  let canControlOverlays = current =>
    counts.contents->Option.isSome && current != Policy.Unavailable
  let readSnapshot = (): snapshot => {
    let status = status()
    {
      status,
      recording: recording.contents,
      state: state.contents,
      failed: failed.contents,
      revision: revision.contents,
      detectedLogLanguage: detectedLogLanguage.contents,
      canControlOverlays: canControlOverlays(status),
      counts: counts.contents,
      observed: observed.contents,
    }
  }
  let listeners = Set.make()
  let snapshot = ref(readSnapshot())
  let depth = ref(0)
  let publish = () => {
    let previous = snapshot.contents
    let next = readSnapshot()
    if (
      previous.status !== next.status ||
      previous.recording !== next.recording ||
      previous.state !== next.state ||
      previous.failed !== next.failed ||
      previous.revision !== next.revision ||
      previous.detectedLogLanguage !== next.detectedLogLanguage ||
      previous.counts !== next.counts ||
      previous.observed !== next.observed
    ) {
      snapshot := next
      listeners->Set.forEach(listener => listener())
    }
  }
  let finish = () => {
    depth := depth.contents - 1
    if depth.contents == 0 {
      publish()
    }
  }
  // Host and UI callbacks can invoke each other synchronously.
  let transaction = effect => {
    depth := depth.contents + 1
    let result = try Ok(effect()) catch {
    | error => Error(error)
    }
    finish()
    switch result {
    | Ok(value) => value
    | Error(JsExn(error)) => JsExn.throw(error)
    | Error(error) => throw(error)
    }
  }

  let updateContext = context =>
    state.contents->Option.forEach(current => {
      let next = setContext(current, context)
      if !sameContext(current.sourceSession.context, next.sourceSession.context) {
        closeRecording()
      }
      state := Some(next)
    })

  let start = (options: options) => {
    let lastInputAt = ref(0.0)
    let reconnectPending = ref(false)
    let lastReconnectAttempt = ref(None)
    let prepared = ref(None)
    let preparationError = ref(None)
    let clear = () => {
      closeRecording()
      cancelPositionQueries(state.contents, None)
      state := None
      detectedLogLanguage := None
      observed := {
          ...observed.contents,
          firstProcessed: None,
          inputSequence: None,
          processedThrough: None,
        }
      options.cleared()
      failed := true
    }
    let reportInputFailure = () =>
      switch preparationError.contents {
      | None => reportKind(options, DiagnosticRecord.InputError)
      | Some(error) =>
        reportDetail(options, DiagnosticRecord.InputPreparationError, error)
        preparationError := None
      }
    let fail = () => {
      reportInputFailure()
      // Retry on a heartbeat after cooldown even if a bad record already cleared state.
      reconnectPending := true
      lastReconnectAttempt := Some(now())
      clear()
    }
    let request = () => {
      try {
        // Each subscription fixes its content. A new source gets fresh runtime state and context.
        let entries = switch prepared.contents {
        | Some(existing) => existing
        | None =>
          let entries = prepare(options.encounters())
          prepared := Some(entries)
          entries
        }
        createPrepared(entries, "validation", options.context())->ignore
        requestStart(entries->Array.map(entry => entry.initialSession)->chatRules)
      } catch {
      | JsExn(error) =>
        preparationError := Some(error->JsExn.message->Option.getOr(exceptionText(error)))
        false
      | _ =>
        preparationError := Some("Content preparation failed")
        false
      }
    }
    let connect = (sourceId, logLanguage) => {
      detectedLogLanguage := logLanguage
      connectingSince := None
      reportKind(options, DiagnosticRecord.Connected)
      reconnectPending := false
      lastReconnectAttempt := None
      observed := {
          ...observed.contents,
          firstProcessed: None,
          inputSequence: None,
          inputSource: Some(sourceId),
          processedThrough: None,
          recovered: false,
          rejectedSequence: None,
        }
      lastInputAt := now()
      let current = try {
        switch prepared.contents {
        | None => JsError.throwWithMessage("Input started before content preparation")
        | Some(entries) => Some(createPrepared(entries, sourceId, options.context()))
        }
      } catch {
      | _ => None
      }
      switch current {
      | None => fail()
      | Some(current) =>
        state := Some(current)
        failed := false
        beginRecording(current, options.contentLanguage)
        options.connected()
      }
    }
    let observeInput = (next: frame, event: input) => {
      lastInputAt := now()
      let previous = observed.contents
      if next.outcome == "discontinuity" || event.kind == "sourceLost" {
        let sourceLost =
          event.kind == "sourceLost" &&
          next.state.session.cleared &&
          next.state.session.alerts->Array.length == 0
        observed := {
            ...previous,
            disconnected: sourceLost || previous.disconnected,
            firstProcessed: None,
            inputSequence: None,
            lostSource: sourceLost ? Some(event.sourceId) : previous.lostSource,
            processedThrough: None,
            recovered: false,
          }
      } else {
        observed := {
            ...previous,
            firstProcessed: previous.firstProcessed->Option.orElse(Some(event.sequence)),
            processedThrough: Some(event.sequence),
          }
        // Wrapped LogLine input carries the same game evidence as its numbered record.
        let session = next.state.session
        let hasGameLog = session.record->Option.map(gameLog)->Option.getOr(false)
        let hasGameEvent =
          event.kind == "overlayEvent" &&
            session.messages->Array.get(0)->Option.map(gameEvent)->Option.getOr(false)
        if next.outcome == "processed" && (hasGameLog || hasGameEvent) {
          observed := {
              ...observed.contents,
              inputSequence: Some(event.sequence),
              recovered: previous.disconnected && previous.lostSource != Some(event.sourceId),
            }
        }
      }
    }
    let applyRecord = (current: state, event: input) => {
      let next = step(current, event)
      switch recorder.contents {
      | Some(item) if item.status == ReplayRecording.Recording =>
        if Some(options.contentLanguage()) != recordedLanguage.contents {
          closeRecording()
        }
      | _ => ()
      }
      switch recorder.contents {
      | Some(item) if item.status == ReplayRecording.Recording =>
        item.append(rawInput(event), Some(current.sourceSession.context.logLanguage))->ignore
        refreshRecording()
      | _ => ()
      }
      options.frame(next, event)
      state := Some(next.state)
      requestPositionUpdates(current, next.state)
      observeInput(next, event)
      if event.kind == "sourceLost" {
        detectedLogLanguage := None
      }
    }
    let rejectInput = () => {
      revision := revision.contents +. 1.0
      connectingSince := None
      fail()
    }
    let receive = incoming =>
      switch inputKind(incoming) {
      | None => rejectInput()
      | Some("inputConfigError") =>
        preparationError := Some(asConfigError(incoming).detail)
        rejectInput()
      | Some("inputStarted") =>
        let input = asStart(incoming)

        // A lost source cannot restore territory state or keep the connection alive.
        if observed.contents.lostSource != Some(input.sourceId) {
          revision := revision.contents +. 1.0
          connect(input.sourceId, input.logLanguage->Option.flatMap(Nullable.toOption))
        }
      | Some(_) =>
        let event = asInput(incoming)
        switch state.contents {
        | Some(current)
          if current.sourceId == event.sourceId &&
            observed.contents.lostSource != Some(event.sourceId) =>
          // Ignore other sources before invalidating the pending image for this source.
          revision := revision.contents +. 1.0
          try {
            applyRecord(current, event)
          } catch {
          | _ =>
            observed := {...observed.contents, rejectedSequence: Some(event.sequence)}
            fail()
          }
        | _ => ()
        }
      }
    let observeLogLanguage = (update: languageUpdate) =>
      switch state.contents {
      | Some(current)
        if current.sourceId == update.sourceId &&
          observed.contents.lostSource != Some(update.sourceId) =>
        let detected = update.locale->Null.toOption
        if detected != detectedLogLanguage.contents {
          detectedLogLanguage := detected
          let logLanguage = options.context().logLanguage
          let currentContext = current.sourceSession.context

          // Automatic observations are recorded at the next input. User edits still end recording.
          if logLanguage != currentContext.logLanguage {
            state :=
              Some(
                setContext(
                  current,
                  withLogLanguage(Dict.make(), currentContext, {logLanguage: logLanguage}),
                ),
              )
          }
        }
      | _ => ()
      }
    let heartbeat = value => {
      counts := Some(value)
      value.gameLogLanguage->Option.forEach(observeLogLanguage)
      let now = now()
      if (
        Policy.canRetry(
          reconnectPending.contents,
          connectingSince.contents,
          lastReconnectAttempt.contents,
          now,
        )
      ) {
        lastReconnectAttempt := Some(now)
        connectingSince := Some(now)
        reportKind(options, DiagnosticRecord.Reconnecting)
        if !request() {
          connectingSince := None
          reportInputFailure()
        }
      }
    }
    let checkTimeout = () => {
      let last = state.contents->Option.map(_ => lastInputAt.contents)
      if Policy.timedOut(last, connectingSince.contents, now()) {
        connectingSince := None
        reportKind(options, DiagnosticRecord.Timeout)
        reconnectPending := true
        lastReconnectAttempt := None
        clear()
      }
    }
    let stopHost = listen(value => transaction(() => heartbeat(value)))
    let stopInput = listenInput(
      event => transaction(() => receive(event)),
      () =>
        transaction(() => {
          connectingSince := Some(now())
          reportKind(options, DiagnosticRecord.Connecting)
        }),
      request,
    )
    let watchdog = setInterval(() => transaction(checkTimeout), 250)
    () =>
      transaction(() => {
        closeRecording()
        cancelPositionQueries(state.contents, None)
        stopHost()
        stopInput()
        clearInterval(watchdog)
      })
  }

  withGetters(
    {
      start: options => transaction(() => start(options)),
      setContext: context => transaction(() => updateContext(context)),
      recordNextSession: () =>
        transaction(() => {
          closeRecording()
          requestedRecording := true
          refreshRecording()
        }),
      stopRecording: () =>
        transaction(() => {
          requestedRecording := false
          closeRecording()
        }),
      discardRecording: () =>
        transaction(() => {
          requestedRecording := false
          recorder := None
          refreshRecording()
        }),
      recordingSnapshot: () => recorder.contents->Option.map(item => item.snapshot()),
      subscribe: listener => {
        listeners->Set.add(listener)->ignore
        () => listeners->Set.delete(listener)->ignore
      },
      getSnapshot: () => snapshot.contents,
    },
    {
      status: getter(status),
      recording: getter(() => recording.contents),
      state: getter(() => state.contents),
      failed: getter(() => failed.contents),
      revision: getter(() => revision.contents),
      detectedLogLanguage: getter(() => detectedLogLanguage.contents),
      canControlOverlays: getter(() => canControlOverlays(status())),
      counts: getter(() => counts.contents),
      observed: getter(() => observed.contents),
    },
  )
}

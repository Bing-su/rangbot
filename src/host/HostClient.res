type surface = HostCodecs.surface =
  | @as("timeline") Timeline | @as("alerts") Alerts | @as("diagnostic") Diagnostic
type positionable = HostCodecs.positionable =
  | @as("timeline") TimelinePosition | @as("alerts") AlertsPosition
type acknowledge = (surface, float, bool, Nullable.t<HostCodecs.diagnosticStatus>) => unit
type positionUpdate = HostCodecs.positionUpdate
type input = HostCodecs.input
type chatRequest = array<ChatRuleCodecs.hostRule>
type evidence = HostProbeFields.evidence
type packetCapture = HostCodecs.inventory
type packetReplay = string
@unboxed
type captureCommand =
  | @as("save") Save
  | @as("discard") Discard
  | @as("stop") Stop
  | @as("status") Status
  | @as("replay") Replay
  | Begin({build: string, region: string, groups: array<string>})

type frame = {
  sourceId: string,
  sequence: float,
  expiresMs: Null.t<float>,
  preview: bool,
  surface: surface,
  frameId: float,
  width: int,
  height: int,
}
type position = HostCodecs.position
type size = {width: int, height: int}
type positionAction = | @as("on") On | @as("off") Off | @as("cancel") Cancel
type restorePosition = (position, option<positionable>, option<size>) => bool
type setPositioning = (positionAction, option<positionable>) => bool
type clearOverlays = option<positionable> => option<bool>

type probeStatus =
  | @as("unavailable") Unavailable
  | @as("timeout") Timeout
  | @as("invalid") Invalid
  | @as("sendFailed") SendFailed
type failedProbe = {status: probeStatus}
type receivedStatus = | @as("received") Received
type receivedProbe = {status: receivedStatus, evidence: evidence}
type probe
external failedProbe: failedProbe => probe = "%identity"
external receivedProbe: receivedProbe => probe = "%identity"

type bridge = HostCodecs.bridge
type event
type timer
type buffer = ArrayBuffer.t
type sharedBuffer = buffer
type receiveShared = (surface, sharedBuffer) => unit
type nativePost
type release
type positionReplyHeader = {kind: string, sourceId: string, sequence: float, elapsedMs: float}
type positionReplyPayload = HostCodecs.positionReplyPayload
type pluginEntry = HostCodecs.pluginEntry
type language = LanguagePreferences.pluginLanguage
type languageUpdate = HostCodecs.languageUpdate
type captureCounts = HostCodecs.packetCounts
type counts = HostCodecs.counts
let codecs = HostCodecs.hostCodecs
let safeParse = ZodSchema.safeParse
@get external data: event => unknown = "data"
@val external environment: unknown = "globalThis"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@val @scope("JSON") external parseJson: string => unknown = "parse"
@val external numberText: float => string = "String"
@scope("crypto") @val external uuid: unit => string = "randomUUID"
@val @scope("globalThis") external setTimeout: (unit => unit, int) => timer = "setTimeout"
@val @scope("globalThis") external clearTimeout: timer => unit = "clearTimeout"
@get external postMethod: bridge => option<nativePost> = "postMessage"
@get external releaseMethod: bridge => option<release> = "releaseBuffer"
@get external capacity: sharedBuffer => int = "byteLength"
@send external post: (bridge, string) => unit = "postMessage"
@send external release: (bridge, sharedBuffer) => unit = "releaseBuffer"
@send external on: (bridge, string, event => unit) => unit = "addEventListener"
@send external off: (bridge, string, event => unit) => unit = "removeEventListener"
@send external getSharedBuffer: (unit => sharedBuffer, event) => sharedBuffer = "call"
@send external toHex: (float, @as(16) _) => string = "toString"
@val @scope("Object")
external mergeReply: (dict<unit>, positionReplyHeader, positionReplyPayload) => unknown = "assign"

external raw: 'value => unknown = "%identity"
external invalidInput: string => input = "%identity"
external surfaceText: positionable => string = "%identity"
external positionActionText: positionAction => string = "%identity"
external captureActionText: captureCommand => string = "%identity"

let findBridge = () =>
  safeParse(codecs.bridgeEnvironment, environment).data->Option.map(value => value.chrome.webview)
let postingBridge = () => findBridge()->Option.filter(bridge => postMethod(bridge)->Option.isSome)
let canPost = () => postingBridge()->Option.isSome
let sendOption = message =>
  postingBridge()->Option.map(bridge => {
    try {
      post(bridge, message())
      true
    } catch {
    | _ => false
    }
  })
let sendCommand = message => sendOption(() => message)->Option.getOr(false)

let listenMessage = (codec, receive) =>
  switch findBridge() {
  | None => () => ()
  | Some(bridge) =>
    let listener = event => safeParse(codec, data(event)).data->Option.forEach(receive)
    on(bridge, "message", listener)
    () => off(bridge, "message", listener)
  }

let probe = async () => {
  switch postingBridge() {
  | None => failedProbe({status: Unavailable})
  | Some(bridge) =>
    let requestId = uuid()->String.replaceAll("-", "")
    let cleanup = ref(() => ())
    await Promise.make((resolve, _) => {
      let receive = event => {
        let data = data(event)
        switch safeParse(codecs.diagnosticEnvelope, data).data {
        | Some(message) if message.requestId == requestId =>
          let result = switch safeParse(codecs.diagnosticResponse, data).data {
          | None => failedProbe({status: Invalid})
          | Some(evidence) => receivedProbe({status: Received, evidence})
          }
          resolve(result)
        | _ => ()
        }
      }
      let timer = setTimeout(() => resolve(failedProbe({status: Timeout})), 3000)
      cleanup :=
        (
          () => {
            clearTimeout(timer)
            off(bridge, "message", receive)
          }
        )

      on(bridge, "message", receive)
      try {
        post(bridge, "rangbot:diagnostics:" ++ requestId)
      } catch {
      | _ => resolve(failedProbe({status: SendFailed}))
      }
    })->Promise.finally(() => cleanup.contents())
  }
}

let listen = receive => listenMessage(codecs.counts, receive)
let listenPluginLog = receive =>
  listenMessage(codecs.pluginLog, message => receive(message.entries))
let listenPacketCapture = (receive, replay) =>
  listenMessage(codecs.packetCapture, message =>
    switch message {
    | Capture(inventory) => receive(inventory)
    | ReplayStatus(status) => replay(status)
    }
  )
let requestPacketCapture = command =>
  switch command {
  | Save | Discard | Stop | Status | Replay =>
    sendCommand("rangbot:capture:" ++ captureActionText(command))
  | Begin({build, region, groups}) =>
    sendCommand(
      "rangbot:capture:start:" ++ build ++ ":" ++ region ++ ":" ++ groups->Array.join(","),
    )
  }

let listenOverlay = receive => listenMessage(codecs.overlayStatus, message => receive(message.ok))
let listenPosition = receive =>
  listenMessage(codecs.positionStatus, message => receive(message.surface, message))
let listenPositionRestore = receive =>
  listenMessage(codecs.positionRestore, message => receive(message.surface, message.ok))
let listenScale = receive => listenMessage(codecs.scaleStatus, message => receive(message.ok))
let listenSurfacePreview = receive =>
  listenMessage(codecs.surfacePreviewStatus, message => receive(message.surface, message.ok))
let setScale = scale =>
  safeParse(codecs.scale, raw(scale)).data->Option.mapOr(false, scale =>
    sendCommand("rangbot:scale:" ++ Int.toString(scale))
  )

let positionPrefix = surface =>
  surface == Some(AlertsPosition) ? "rangbot:position:alerts:" : "rangbot:position:"
let restorePosition: restorePosition = (position, surface, size) =>
  switch safeParse(codecs.hostPosition, raw(position)).data {
  | None => false
  | Some(position) =>
    let prefix =
      positionPrefix(surface) ++
      "set:" ++
      numberText(position.left) ++
      "," ++
      numberText(position.top)
    switch size {
    | None => sendCommand(prefix)
    | Some(size) =>
      safeParse(codecs.surfaceSize, raw(size)).data->Option.mapOr(false, size =>
        sendCommand(prefix ++ "," ++ numberText(size.width) ++ "," ++ numberText(size.height))
      )
    }
  }

let setPositioning: setPositioning = (action, surface) =>
  sendCommand(positionPrefix(surface) ++ positionActionText(action))
let requestStart = rules =>
  switch safeParse(codecs.chatRules, raw(rules)).data {
  | None => false
  | Some(rules) =>
    try {
      let encoded = stringify(rules)
      encoded->String.length <= 65_536 && sendCommand("rangbot:start:" ++ encoded)
    } catch {
    | _ => false
    }
  }

type positionRequest = {
  actorIds?: array<string>,
  bnpcId?: float,
  targetName?: string,
  required?: array<PositionQueryFields.required>,
  issuedSequence: float,
  requestId: string,
  maxAgeMs: float,
  expiresAtMs: float,
  notBeforeMs?: float,
}
@get external targetName: positionRequest => string = "targetName"
let requestPositions = (sourceId, zoneId, request: positionRequest) =>
  sendOption(() => {
    let selection = switch (request.actorIds, request.bnpcId) {
    | (Some(actors), _) => actors->Array.join(",")
    | (None, Some(bnpc)) => "npc:" ++ toHex(bnpc)->String.toUpperCase
    | _ => "name:" ++ zoneId ++ ":" ++ targetName(request)
    }
    let required =
      request.required->Option.mapOr("", fields =>
        fields->Array.map(field => (field :> string))->Array.join(",")
      )
    "rangbot:query-positions:" ++
    [
      sourceId,
      numberText(request.issuedSequence),
      request.requestId,
      numberText(request.maxAgeMs),
      numberText(request.expiresAtMs),
      numberText(request.notBeforeMs->Option.getOr(0.0)),
      required,
      selection,
    ]->Array.join("|")
  })->ignore
let cancelPositionQuery = (sourceId, requestId) =>
  sendCommand("rangbot:cancel-position-query:" ++ sourceId ++ "|" ++ requestId)

let readPositionReply = rawMessage =>
  switch safeParse(codecs.positionReplyEnvelope, rawMessage).data {
  | None => None
  | Some(message) =>
    try {
      let reply = ZodSchema.parse(codecs.positionReplyPayload, parseJson(message.payload))
      let header: positionReplyHeader = {
        kind: message.kind,
        sourceId: message.sourceId,
        sequence: message.sequence,
        elapsedMs: message.elapsedMs,
      }
      Some(mergeReply(Dict.make(), header, reply))
    } catch {
    | _ => None
    }
  }

type inputListener = {
  acceptsSource: (string, string) => bool,
  receive: input => unit,
  onConnecting: unit => unit,
  startRequest: unit => bool,
}

let listenInput = ({acceptsSource, receive, onConnecting, startRequest}: inputListener) =>
  switch postingBridge() {
  | None => () => ()
  | Some(bridge) =>
    let onMessage = event => {
      let raw = data(event)
      switch safeParse(codecs.inputEnvelope, raw).data {
      | None => ()
      | Some({kind, sourceId: id}) if !acceptsSource(kind, id) => ()
      | Some(envelope) =>
        let input = if envelope.kind == HostCodecs.inputStartKind {
          safeParse(codecs.start, raw).data
        } else if envelope.kind == "inputConfigError" {
          safeParse(codecs.inputConfigError, raw).data
        } else if envelope.kind == "positionQueryResult" {
          safeParse(codecs.orderedInput, readPositionReply(raw)->Option.getOr(raw)).data
        } else {
          safeParse(codecs.orderedInput, raw).data
        }
        receive(input->Option.getOr(invalidInput("invalid")))
      }
    }
    on(bridge, "message", onMessage)
    onConnecting()
    if !startRequest() {
      receive(invalidInput("invalid"))
    }
    () => off(bridge, "message", onMessage)
  }

let clearOverlays: clearOverlays = surface =>
  sendOption(() =>
    surface->Option.mapOr("rangbot:clear", surface =>
      "rangbot:surface-clear:" ++ surfaceText(surface)
    )
  )
let previewSurface = surface => sendCommand("rangbot:surface-preview:" ++ surfaceText(surface))
let postSurface = (frame: frame) =>
  // Only the descriptor travels as a message. Pixel data stays in shared memory.
  sendOption(() => "rangbot:surface:" ++ stringify(frame))

let connectSurfaces = (receive: receiveShared, acknowledge: acknowledge, fail) =>
  switch postingBridge() {
  | None => () => ()
  | Some(bridge) =>
    let buffers = Map.make()
    let disconnected = ref(false)
    let releaseBuffer = buffer => {
      if releaseMethod(bridge)->Option.isSome {
        try {
          release(bridge, buffer)
        } catch {
        | _ => fail()
        }
      }
    }
    let timeout = setTimeout(() => {
      if !(buffers->Map.has(Timeline)) || !(buffers->Map.has(Alerts)) {
        fail()
      }
    }, 3000)
    let shared = event =>
      switch safeParse(codecs.overlayBuffer, raw(event)).data {
      | None => fail()
      | Some(shared) =>
        try {
          let buffer = getSharedBuffer(shared.getBuffer, event)
          let {surface, capacity: expected} = shared.additionalData
          if capacity(buffer) != expected {
            releaseBuffer(buffer)
            fail()
          } else {
            let previous = buffers->Map.get(surface)
            if previous->Option.mapOr(true, old => old !== buffer) {
              try {
                receive(surface, buffer)
              } catch {
              | error =>
                releaseBuffer(buffer)
                throw(error)
              }
              if disconnected.contents {
                releaseBuffer(buffer)
              } else {
                buffers->Map.set(surface, buffer)
                previous->Option.forEach(releaseBuffer)
              }
            }
          }
        } catch {
        | _ => fail()
        }
      }
    let presented = event =>
      safeParse(codecs.surfacePresented, data(event)).data->Option.forEach(frame =>
        acknowledge(frame.surface, frame.frameId, frame.ok, frame.diagnostic)
      )
    on(bridge, "sharedbufferreceived", shared)
    on(bridge, "message", presented)
    try {
      post(bridge, "rangbot:surfaces:connect")
    } catch {
    | _ => fail()
    }
    () => {
      if !disconnected.contents {
        disconnected := true
        clearTimeout(timeout)
        off(bridge, "sharedbufferreceived", shared)
        off(bridge, "message", presented)
        buffers->Map.forEach(releaseBuffer)
        buffers->Map.clear
      }
    }
  }

type client = {
  canPost: unit => bool,
  cancelPositionQuery: (string, string) => bool,
  listenSurfacePreview: ((positionable, bool) => unit) => unit => unit,
  previewSurface: positionable => bool,
  connectSurfaces: (receiveShared, acknowledge, unit => unit) => unit => unit,
  postSurface: frame => option<bool>,
  listen: (counts => unit) => unit => unit,
  listenInput: inputListener => unit => unit,
  listenOverlay: (bool => unit) => unit => unit,
  listenPacketCapture: (packetCapture => unit, packetReplay => unit) => unit => unit,
  listenPluginLog: (array<pluginEntry> => unit) => unit => unit,
  listenPosition: ((positionable, positionUpdate) => unit) => unit => unit,
  listenPositionRestore: ((positionable, bool) => unit) => unit => unit,
  listenScale: (bool => unit) => unit => unit,
  probe: unit => promise<probe>,
  requestPacketCapture: captureCommand => bool,
  requestPositions: (string, string, positionRequest) => unit,
  requestStart: chatRequest => bool,
  restorePosition: restorePosition,
  clearOverlays: clearOverlays,
  setPositioning: setPositioning,
  setScale: float => bool,
}

let hostClient: client = {
  canPost,
  cancelPositionQuery,
  listenSurfacePreview,
  previewSurface,
  connectSurfaces,
  postSurface,
  listen,
  listenInput,
  listenOverlay,
  listenPacketCapture,
  listenPluginLog,
  listenPosition,
  listenPositionRestore,
  listenScale,
  probe,
  requestPacketCapture,
  requestPositions,
  requestStart,
  restorePosition,
  clearOverlays,
  setPositioning,
  setScale,
}

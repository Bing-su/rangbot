type surface = | @as("timeline") Timeline | @as("alerts") Alerts | @as("diagnostic") Diagnostic
type positionable = | @as("timeline") TimelinePosition | @as("alerts") AlertsPosition
type acknowledge = (surface, float, bool, Nullable.t<string>) => unit
type positionUpdate = {surface: positionable}
type input
type chatRequest
type evidence = HostProbeFields.evidence
type packetCapture
type packetReplay
@unboxed
type captureCommand =
  | @as("save") Save
  | @as("discard") Discard
  | @as("stop") Stop
  | @as("status") Status
  | @as("replay") Replay
  | Begin({build: string, region: string, groups: array<string>})

type result = {ok: bool}
type surfaceResult = {surface: positionable, ok: bool}
type presentation = {surface: surface, frameId: float, ok: bool, diagnostic: Nullable.t<string>}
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
type position = {left: float, top: float}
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

type bridge
type event
type timer
type buffer = Js.TypedArray2.ArrayBuffer.t
type sharedBuffer = buffer
type receiveShared = (surface, sharedBuffer) => unit
type nativePost
type chrome = {webview: bridge}
type environment = {chrome: chrome}
type release
type diagnosticEnvelope = {requestId: string}
type positionReply = {
  kind: string,
  sourceId: string,
  sequence: float,
  elapsedMs: float,
  payload: string,
}
type positionReplyHeader = {kind: string, sourceId: string, sequence: float, elapsedMs: float}
type positionReplyPayload
type packetMessage = {kind: string}
type pluginEntry = {id: int, time: float, level: string, source: string, code: string}
type language = string
type languageUpdate = {sourceId: string, locale: Null.t<language>}
type captureCounts = {networkCast: int, networkZone: int, parsedCast: int, parsedZone: int}
type counts = {
  live: int,
  imported: int,
  captureCounts: option<captureCounts>,
  packetProfile?: string,
  gameLogLanguage?: languageUpdate,
}
type pluginLog = {entries: array<pluginEntry>}
type inputEnvelope = {kind: string}
type metadata = {surface: surface, capacity: int}
type sharedEvent = {additionalData: metadata, getBuffer: unit => sharedBuffer}
type parsed<'value> = {data: option<'value>}
type schema<'value>
type codecs = {
  bridgeEnvironment: schema<environment>,
  diagnosticEnvelope: schema<diagnosticEnvelope>,
  diagnosticResponse: schema<evidence>,
  counts: schema<counts>,
  pluginLog: schema<pluginLog>,
  packetCapture: schema<packetMessage>,
  overlayStatus: schema<result>,
  positionStatus: schema<positionUpdate>,
  positionRestore: schema<surfaceResult>,
  scaleStatus: schema<result>,
  scale: schema<float>,
  hostPosition: schema<position>,
  surfaceSize: schema<size>,
  chatRules: schema<unknown>,
  positionReplyEnvelope: schema<positionReply>,
  positionReplyPayload: schema<positionReplyPayload>,
  inputEnvelope: schema<inputEnvelope>,
  inputConfigError: schema<input>,
  start: schema<input>,
  orderedInput: schema<input>,
  overlayBuffer: schema<sharedEvent>,
  surfacePresented: schema<presentation>,
  surfacePreviewStatus: schema<surfaceResult>,
}
@module("./HostCodecs.res.js") external codecs: codecs = "hostCodecs"
@module("./HostCodecs.res.js") external inputStartKind: string = "inputStartKind"
@send external parse: (schema<'value>, unknown) => 'value = "parse"
@send external safeParse: (schema<'value>, unknown) => parsed<'value> = "safeParse"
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
@get external replayStatus: packetMessage => packetReplay = "status"
@send external post: (bridge, string) => unit = "postMessage"
@send external release: (bridge, sharedBuffer) => unit = "releaseBuffer"
@send external on: (bridge, string, event => unit) => unit = "addEventListener"
@send external off: (bridge, string, event => unit) => unit = "removeEventListener"
@send external getSharedBuffer: (unit => sharedBuffer, event) => sharedBuffer = "call"
@send external toHex: (float, @as(16) _) => string = "toString"
@val @scope("Object")
external mergeReply: (dict<unit>, positionReplyHeader, positionReplyPayload) => unknown = "assign"

external raw: 'value => unknown = "%identity"
external asCapture: packetMessage => packetCapture = "%identity"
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
    if message.kind == "packetReplayStatus" {
      replay(replayStatus(message))
    } else {
      receive(asCapture(message))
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
    sendCommand("rangbot:scale:" ++ numberText(scale))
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
        sendCommand(prefix ++ "," ++ Int.toString(size.width) ++ "," ++ Int.toString(size.height))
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
  required?: array<string>,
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
    let required = request.required->Option.mapOr("", fields => fields->Array.join(","))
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
      let reply = parse(codecs.positionReplyPayload, parseJson(message.payload))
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

let listenInput = (receive, onConnecting, startRequest) =>
  switch postingBridge() {
  | None => () => ()
  | Some(bridge) =>
    let onMessage = event => {
      let raw = data(event)
      switch safeParse(codecs.inputEnvelope, raw).data {
      | None => ()
      | Some(envelope) =>
        let input = if envelope.kind == inputStartKind {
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
    let buffers = []
    let received = Set.make()
    let timeout = setTimeout(() => {
      if !(received->Set.has(Timeline)) || !(received->Set.has(Alerts)) {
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
            fail()
          } else {
            buffers->Array.push(buffer)->ignore
            received->Set.add(surface)->ignore
            receive(surface, buffer)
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
      clearTimeout(timeout)
      off(bridge, "sharedbufferreceived", shared)
      off(bridge, "message", presented)
      if releaseMethod(bridge)->Option.isSome {
        buffers->Array.forEach(release(bridge, _))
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
  listenInput: (input => unit, unit => unit, unit => bool) => unit => unit,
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

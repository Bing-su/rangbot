open ZodSchema

type raw = unknown
type diagnosticStatus =
  | @as("displayed") Displayed
  | @as("unavailable") Unavailable
  | @as("failed") Failed
type layout = {
  group: string,
  family: string,
  opcode: int,
  minimumPayloadBytes: int,
  actualPayloadBytes: Nullable.t<int>,
  lengthMismatches: float,
  lastMismatchBytes: Nullable.t<int>,
  received: float,
  produced: float,
  decodeRejected: float,
  queueRejected: float,
}
type sample = {family: string, captureOnly: bool, matching: float, mismatched: float}
type inventory = {
  status: string,
  build: Nullable.t<string>,
  region: Nullable.t<string>,
  groups: array<string>,
  captureOnlyGroups: array<string>,
  layouts: Nullable.t<array<layout>>,
  samples: array<sample>,
}
type surface = | @as("timeline") Timeline | @as("alerts") Alerts | @as("diagnostic") Diagnostic
type positionable = | @as("timeline") TimelinePosition | @as("alerts") AlertsPosition
type positionUpdate = {
  surface: positionable,
  enabled: bool,
  size?: SurfacePosition.size,
  position?: SurfacePosition.position,
}
type input
type languageUpdate = {sourceId: string, locale: Null.t<LanguagePreferences.pluginLanguage>}
type position = {left: float, top: float}
type packetMessage = Capture(inventory) | ReplayStatus(string)
type result = {ok: bool}
type surfaceResult = {surface: positionable, ok: bool}
type presentation = {
  surface: surface,
  frameId: float,
  ok: bool,
  diagnostic: Nullable.t<diagnosticStatus>,
}
type bridge
type chrome = {webview: bridge}
type environment = {chrome: chrome}
type sharedBuffer = ArrayBuffer.t
type diagnosticEnvelope = {requestId: string}
type positionReply = {
  kind: string,
  sourceId: string,
  sequence: float,
  elapsedMs: float,
  payload: string,
}
type pluginEntry = {id: int, time: float, level: string, source: string, code: string}
type pluginLog = {entries: array<pluginEntry>}
type inputEnvelope = {kind: string, sourceId?: string}
type metadata = {surface: surface, capacity: int}
type sharedEvent = {additionalData: metadata, getBuffer: unit => sharedBuffer}
type positionReplyPayload = {requestId: string, result: PositionQuery.reply}
type packetCounts = {
  networkCast: float,
  networkZone: float,
  parsedCast: float,
  parsedZone: float,
}
type countsWire = {
  kind: string,
  live: float,
  imported: float,
  packetProfile?: string,
  gameLogLanguage?: languageUpdate,
  shapes?: packetCounts,
}
type counts = {
  kind: string,
  live: float,
  imported: float,
  packetProfile?: string,
  gameLogLanguage?: languageUpdate,
  captureCounts: option<packetCounts>,
}
type countFields = {captureCounts: option<packetCounts>}

@module("zod") @scope("z") external callable: unit => t<raw> = "function"
@module("zod") @scope("z") external callableWith: 'options => t<raw> = "function"
@module("zod") @scope("z") external custom: (raw => bool) => t<raw> = "custom"
@module("zod") @scope("z") external instance: 'constructor => t<raw> = "instanceof"
@module("zod") @scope("z") external uint32: unit => t<float> = "uint32"
@val external arrayBuffer: raw = "ArrayBuffer"
@val @scope("Object") external mergeShape: (dict<raw>, 'a, 'b) => 'c = "assign"
@module("es-toolkit") external dropWireCounts: (countsWire, array<string>) => raw = "omit"
@val @scope("Object") external addCounts: (raw, countFields) => counts = "assign"

let message = (kind, fields) => strict(mergeShape(Dict.make(), {"kind": literal(kind)}, fields))
let result = kind => message(kind, {"ok": boolean()})
let counter = finiteNumber()->integral->nonnegativeFloat
let positiveCounter = counter->positive
let nullableText = text()->nullable
let nullableCounter = counter->nullable
let nullablePositiveCounter = positiveCounter->nullable
let packetProfile = enumeration(["Active", "ProfileUnavailable", "Unavailable", "WaitingForBuild"])
let captureStatus = enumeration([
  "Idle",
  "Ready",
  "Recording",
  "Saved",
  "SaveFailed",
  "Unavailable",
])
let replayStatus = enumeration(["Idle", "Running", "Completed", "Failed"])
let packetName = text()->matchText(/^[A-Za-z0-9]{1,64}$/)
let positionable = enumeration(["timeline", "alerts"])
let surface = enumeration(["timeline", "alerts", "diagnostic"])

let captureCounts: t<packetCounts> = strict({
  "networkCast": counter,
  "networkZone": counter,
  "parsedCast": counter,
  "parsedZone": counter,
})
let pluginLog = message(
  "pluginLog",
  {
    "entries": strict({
      "id": positiveCounter,
      "time": counter->maxFloat(8_640_000_000_000_000.0),
      "level": enumeration(["info", "warning", "error"]),
      "source": enumeration(["connection", "packets", "overlay"]),
      "code": text()->matchText(/^[A-Z_]+$/)->limitText(64),
    })
    ->array
    ->maxItems(100),
  },
)
let replayEvidence: t<raw> = strict({
  "build": text(),
  "elapsedMs": counter,
  "emittingPackets": counter,
  "lengthMismatch": counter,
  "noOutput": counter,
  "packets": counter,
  "produced": counter,
  "profileMatched": boolean(),
  "region": text(),
  "regionSource": enumeration(["packet", "operator", "profile"]),
  "rejected": counter,
  "truncated": counter,
  "unknownOpcode": counter,
})
let packetLayout: t<raw> = strict({
  "group": packetName,
  "family": packetName,
  "opcode": uint32()->maxFloat(65535.0),
  "minimumPayloadBytes": positiveCounter,
  "actualPayloadBytes": nullableCounter,
  "lengthMismatches": counter,
  "lastMismatchBytes": nullableCounter,
  "received": counter,
  "noOutput": counter,
  "decodeRejected": counter,
  "decodeLogId": nullablePositiveCounter,
  "produced": counter,
  "queued": counter,
  "queueRejected": counter,
  "firstSequence": nullablePositiveCounter,
  "lastSequence": nullablePositiveCounter,
})
let diagnosticResponse: t<HostProbeFields.evidence> = message(
  "hostDiagnostics",
  {
    "requestId": text()->matchText(/^[0-9a-f]{32}$/),
    "pluginVersion": nullableText,
    "actVersion": nullableText,
    "gameBuild": nullableText,
    "gameSourceLost": nullableText,
    "region": nullableText,
    "inputSource": nullableText,
    "processSubscribed": boolean(),
    "packetSubscribed": boolean(),
    "packetProfile": packetProfile,
    "packetProfileIssue": literal("AMBIGUOUS_REGION")->nullable,
    "packetCallbacks": counter,
    "packetAttachAttempts": counter,
    "packetAttachFailures": counter,
    "packetAttachLogId": nullablePositiveCounter,
    "packetInvalidFrames": counter,
    "packetHeaderChecks": counter,
    "territoryResets": counter,
    "unsupportedFamilies": text()->matchText(/^[A-Za-z0-9]+$/)->array->maxItems(64),
    "packetFamilies": packetLayout->array->maxItems(64),
    "overlayReady": boolean(),
    "overlayWidth": nullableCounter,
    "overlayHeight": nullableCounter,
    "overlayPositionVisible": boolean()->nullable,
    "overlayFrameSequence": nullablePositiveCounter,
    "captureStatus": captureStatus,
    "captureStarted": boolean(),
    "captureStopped": boolean(),
    "captureSaved": boolean(),
    "replayStatus": replayStatus,
    "replayEvidence": replayEvidence->nullable,
  },
)
let language: t<languageUpdate> = strict({
  "sourceId": OrderedInputCodec.sourceIdentifier,
  "locale": LanguagePreferences.languagePreferences.pluginLanguage->nullable,
})
let countsWire: t<countsWire> = message(
  "spikeCounts",
  {
    "imported": counter,
    "live": counter,
    "packetProfile": packetProfile->optional,
    "gameLogLanguage": language->optional,
    "shapes": captureCounts->optional,
  },
)
let counts =
  countsWire->transform(wire =>
    addCounts(dropWireCounts(wire, ["shapes"]), {captureCounts: wire.shapes})
  )
let inputStartKind = "inputStarted"
let start = message(
  inputStartKind,
  {
    "sourceId": OrderedInputCodec.sourceIdentifier,
    "logLanguage": LanguagePreferences.languagePreferences.pluginLanguage->nullish,
  },
)
let packetCaptureStatus: t<inventory> = message(
  "packetCaptureStatus",
  {
    "status": captureStatus,
    "build": nullableText,
    "region": nullableText,
    "groups": packetName->array->maxItems(64),
    "captureOnlyGroups": packetName->array->maxItems(64),
    "layouts": packetLayout->array->maxItems(64)->nullable,
    "samples": strict({
      "family": packetName,
      "captureOnly": boolean(),
      "matching": counter,
      "mismatched": counter,
    })
    ->array
    ->maxItems(64),
  },
)
let hostPosition = strict({"left": int32(), "top": int32()})
let positionStatus = message(
  "positionStatus",
  {
    "size": SurfaceOptions.surfaceSize.schema->optional,
    "enabled": boolean(),
    "surface": positionable,
    "position": hostPosition->optional,
  },
)
let positionRestore = message("positionRestore", {"surface": positionable, "ok": boolean()})
let bridgeMethods: t<raw> = object({
  "addEventListener": callable(),
  "removeEventListener": callable(),
  "postMessage": callable()->optional,
  "releaseBuffer": callable()->optional,
})
// Preserve the original WebView receiver when extracting the bridge.
let bridge = custom(value => safeParse(bridgeMethods, value).data->Option.isSome)
let bridgeEnvironment: t<environment> = object({"chrome": object({"webview": bridge})})
let diagnosticEnvelope = object({"kind": literal("hostDiagnostics"), "requestId": text()})
let positionReplyEnvelope = message(
  "positionQueryResult",
  {
    "sourceId": text(),
    "sequence": finiteNumber(),
    "elapsedMs": finiteNumber(),
    // Allow the largest native actor-table reply that fits in the host event budget.
    "payload": text()->limitText(256 * 1024),
  },
)
let positionReplyPayload = strict(PositionQuery.positionQuery.reply)
let inputConfigErrorKind = "inputConfigError"
let inputEnvelope = object({
  // An invalid or missing ID cannot establish that a message is foreign.
  // Leave it to the full schema to report the malformed input.
  "sourceId": unknown()
  ->transform(value => safeParse(OrderedInputCodec.sourceIdentifier, value).data)
  ->optional,
  "kind": enumeration(
    [inputStartKind, inputConfigErrorKind]->Array.concat(OrderedInputCodec.inputKinds),
  ),
})
let inputConfigError = message(
  inputConfigErrorKind,
  {
    "detail": text()->matchText(/^ChatFilter(?:\[\d{1,3}\])?: [A-Za-z0-9_]{1,100}$/),
  },
)
type replayNotice = {status: string}
let replayNotice: t<replayNotice> = message("packetReplayStatus", {"status": replayStatus})
let packetCapture = union([
  packetCaptureStatus->transform(value => Capture(value)),
  replayNotice->transform(value => ReplayStatus(value.status)),
])
let overlayBuffer = object({
  "additionalData": message(
    "overlayBuffer",
    {
      "surface": surface,
      "capacity": literal(5_760_000),
    },
  ),
  "getBuffer": callableWith({"output": instance(arrayBuffer)}),
})
let surfacePresented = message(
  "surfacePresented",
  {
    "surface": surface,
    "frameId": positiveCounter,
    "ok": boolean(),
    "diagnostic": enumeration([Displayed, Unavailable, Failed])->nullish,
  },
)
let surfacePreviewStatus = message(
  "surfacePreviewStatus",
  {"surface": positionable, "ok": boolean()},
)

let chatRules: t<raw> = variant(ChatRuleCodecs.chatRulesSchema)

type codecs = {
  bridgeEnvironment: t<environment>,
  diagnosticEnvelope: t<diagnosticEnvelope>,
  diagnosticResponse: t<HostProbeFields.evidence>,
  counts: t<counts>,
  pluginLog: t<pluginLog>,
  packetCapture: t<packetMessage>,
  overlayStatus: t<result>,
  positionStatus: t<positionUpdate>,
  positionRestore: t<surfaceResult>,
  scaleStatus: t<result>,
  scale: t<SurfaceOptions.scale>,
  hostPosition: t<position>,
  surfaceSize: t<SurfaceOptions.dimensions>,
  chatRules: t<raw>,
  positionReplyEnvelope: t<positionReply>,
  positionReplyPayload: t<positionReplyPayload>,
  inputEnvelope: t<inputEnvelope>,
  inputConfigError: t<input>,
  start: t<input>,
  orderedInput: t<input>,
  overlayBuffer: t<sharedEvent>,
  surfacePresented: t<presentation>,
  surfacePreviewStatus: t<surfaceResult>,
}
let hostCodecs: codecs = {
  bridgeEnvironment,
  diagnosticEnvelope,
  diagnosticResponse,
  counts,
  pluginLog,
  packetCapture,
  overlayStatus: result("overlayStatus"),
  positionStatus,
  positionRestore,
  scaleStatus: result("scaleStatus"),
  scale: SurfaceOptions.overlayScale.schema,
  hostPosition,
  surfaceSize: SurfaceOptions.surfaceSize.schema,
  chatRules,
  positionReplyEnvelope,
  positionReplyPayload,
  inputEnvelope,
  inputConfigError,
  start,
  orderedInput: variant(OrderedInputCodec.inputProtocol),
  overlayBuffer,
  surfacePresented,
  surfacePreviewStatus,
}

type raw = {kind: string, elapsedMs: float, sequence: float}

type logEvent = LogInput.event
type logParse = LogInput.parsed
type logRecord = ProtocolLogReader.recordData
type readLog = LogInput.read
type overlayEvent = OverlayDecoder.event
type message = OverlayInput.message

type t = {
  kind: string,
  elapsedMs: float,
  sequence: float,
  parsed?: logParse,
  record?: logRecord,
  messages?: array<message>,
  message?: message,
  observationIssue?: string,
}
type overlayHeader = {@as("type") eventType?: string}
type messages = {messages: array<message>}
type messageField = {message: option<message>}
type territory = {zoneId: string}
type partyFailure = {kind: string, observationIssue: string}
type wrappedLog = {
  kind: string,
  elapsedMs: float,
  sequence: float,
  line: string,
  messages: array<message>,
}

@get external line: raw => string = "line"
@get external payload: raw => string = "payload"
@get external zoneId: raw => string = "zoneId"
@get external eventLine: overlayEvent => string = "rawLine"
@val @scope("JSON") external parseHeader: string => Nullable.t<overlayHeader> = "parse"
@val @scope("Object") external finishLog: (dict<unit>, raw, readLog, messages) => t = "assign"
@val @scope("Object") external packLog: (dict<unit>, readLog, wrappedLog) => t = "assign"
@val @scope("Object") external packMessage: (dict<unit>, raw, messageField) => t = "assign"
@val @scope("Object") external packTerritory: (dict<unit>, raw, territory) => t = "assign"
@val @scope("Object") external packWithdrawn: (dict<unit>, raw, partyFailure) => t = "assign"
@val @scope("Object") external freeze: array<'value> => array<'value> = "freeze"
external simple: raw => t = "%identity"

let isPartyPayload = payload =>
  try {
    switch parseHeader(payload)->Nullable.toOption {
    | Some(header) => header.eventType == Some("PartyChanged")
    | None => false
    }
  } catch {
  | _ => false
  }

let prepareOverlay = (raw: raw) => {
  let payload = payload(raw)
  let message = try Ok(OverlayInput.read(payload)) catch {
  | JsExn(error) =>
    if isPartyPayload(payload) {
      Error(error->JsExn.message->Option.getOr("Invalid party roster"))
    } else {
      JsExn.throw(error)
    }
  | error => throw(error)
  }
  switch message {
  | Error(reason) =>
    // A malformed roster withdraws just its own evidence.
    packWithdrawn(Dict.make(), raw, {kind: "partyRosterUnavailable", observationIssue: reason})
  | Ok(Some(message)) if message.event.eventType == "LogLine" =>
    // Preserve the transport message and source clock while sharing numbered log observations.
    let line = eventLine(message.event)
    packLog(
      Dict.make(),
      LogInput.read(line),
      {
        kind: "log",
        elapsedMs: raw.elapsedMs,
        sequence: raw.sequence,
        line,
        messages: freeze([message]),
      },
    )
  | Ok(message) => packMessage(Dict.make(), raw, {message: message})
  }
}

let prepare = (input: raw) => {
  switch input.kind {
  | "log" =>
    let read = LogInput.read(line(input))
    finishLog(Dict.make(), input, read, {messages: OverlayInput.fromLog(read)})
  | "overlayEvent" => prepareOverlay(input)
  | "zoneSnapshot" => packTerritory(Dict.make(), input, {zoneId: zoneId(input)->String.toUpperCase})
  | _ => simple(input)
  }
}

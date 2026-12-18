type raw = OrderedInputCodec.session

type logEvent = LogInput.event
type logParse = LogInput.parsed
type logRecord = ProtocolLogReader.recordData
type readLog = LogInput.read
type overlayEvent = OverlayDecoder.event
type message = OverlayInput.message

type t = {
  ...raw,
  parsed?: logParse,
  record?: logRecord,
  messages?: array<message>,
  message?: message,
  observationIssue?: string,
}
type overlayHeader = {@as("type") eventType?: string}
@val @scope("JSON") external parseHeader: string => Nullable.t<overlayHeader> = "parse"
@val @scope("Object") external freeze: array<'value> => array<'value> = "freeze"
let log = (input: t, line, wrapped): t => {
  let read = LogInput.read(line)
  let messages = switch wrapped {
  | Some(message) => freeze([message])
  | None => OverlayInput.fromLog(read)
  }
  {...input, kind: "log", payload: ?None, line, parsed: read.parsed, record: ?read.record, messages}
}

let isPartyPayload = payload =>
  try {
    switch parseHeader(payload)->Nullable.toOption {
    | Some(header) => header.eventType == Some("PartyChanged")
    | None => false
    }
  } catch {
  | _ => false
  }

let prepareOverlay = (raw: t): t => {
  let payload = raw.payload->Option.getOrThrow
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
  | Error(reason) => // A malformed roster withdraws just its own evidence.
    {...raw, kind: "partyRosterUnavailable", observationIssue: reason}
  | Ok(Some(message)) if message.event.eventType == "LogLine" =>
    // Preserve the transport message and source clock while sharing numbered log observations.
    let line = message.event.rawLine->Option.getOrThrow
    log(raw, line, Some(message))
  | Ok(message) => {...raw, ?message}
  }
}

let prepare = (input: raw): t => {
  let {kind, elapsedMs, sequence} = input
  let base: t = {kind, elapsedMs, sequence}
  switch kind {
  | "log" => log(base, input.line->Option.getOrThrow, None)
  | "overlayEvent" => prepareOverlay({...base, payload: ?input.payload})
  | "zoneSnapshot" => {...base, zoneId: input.zoneId->Option.getOrThrow->String.toUpperCase}
  | "playerSnapshot" => {
      ...base,
      playerId: ?input.playerId,
      playerName: ?input.playerName,
      job: ?input.job,
    }
  | "positionQueryResult" => {...base, requestId: ?input.requestId, result: ?input.result}
  | _ => base
  }
}

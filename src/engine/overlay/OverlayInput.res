type gauge = JobGauge.reading
type message = {
  event: OverlayDecoder.event,
  raw: string,
  gauge?: gauge,
}
type logLine = {
  line: array<string>,
  rawLine: string,
  @as("type") eventType: string,
}

external capture: OverlayDecoder.event => JobGauge.capture = "%identity"
let gauge = event => JobGauge.decode(capture(event))
@val @scope("Object") external freeze: 'data => 'data = "freeze"
@val @scope("Object")
external values: Type.Classify.object => array<OverlayDecoder.untrusted> = "values"
@val @scope("JSON") external encode: 'value => string = "stringify"
@val @scope("Number") external parseInteger: (string, int) => float = "parseInt"
external rawValue: 'input => OverlayDecoder.untrusted = "%identity"
external lineEvent: logLine => OverlayDecoder.event = "%identity"

// The parser owns the JSON tree. Freeze children before sharing it as observation evidence.
let freezeEvent = (event: OverlayDecoder.event) => {
  let pending = [rawValue(event)]
  while pending->Array.length > 0 {
    switch pending->Array.pop {
    | None => ()
    | Some(value) =>
      switch Type.Classify.classify(value) {
      | Object(value) =>
        values(value)->Array.forEach(child => pending->Array.push(child))
        freeze(value)->ignore
      | _ => ()
      }
    }
  }
  event
}

let read = raw =>
  switch OverlayCodecs.parseEvent(rawValue(raw)) {
  | OverlayDecoder.Invalid({reason}) =>
    JsError.throwWithMessage("Invalid supported OverlayPlugin event: " ++ reason)
  | OverlayDecoder.Ignored(_) => None
  | OverlayDecoder.Event({event}) =>
    let event = freezeEvent(event)
    Some(
      freeze(
        event.eventType == "JobGaugeChanged"
          ? {event, raw, gauge: freeze(gauge(event))}
          : {event, raw},
      ),
    )
  }

let derivedIdentity = (text, radix, envelope) => {
  // ACT map IDs are decimal. Actor and territory IDs use hexadecimal.
  if radix == 10 && !RegExp.test(/^\d+$/, text) {
    None
  } else {
    let id = parseInteger(text, radix)
    id <= 4_294_967_295.0 ? read(encode(envelope(id))) : None
  }
}

let fromObservation = (parsed: LogInput.parsed) =>
  // The original ACT line retains responsibility for session transitions and receipt order.
  switch parsed {
  | Event({event: Zone({zoneId, name})}) =>
    derivedIdentity(zoneId, 16, id => {"type": "ChangeZone", "zoneID": id, "zoneName": name})
  | Event({event: Player({playerId, name})}) =>
    derivedIdentity(playerId, 16, id =>
      {"charID": id, "charName": name, "type": "ChangePrimaryPlayer"}
    )
  | Event({event: Map({id, placeName, placeNameSub, regionName})}) =>
    derivedIdentity(id, 10, id =>
      {
        "mapID": id,
        "placeName": placeName,
        "placeNameSub": placeNameSub,
        "regionName": regionName,
        "type": "ChangeMap",
      }
    )
  | Event({event: InCombat({inACTCombat, inGameCombat})}) =>
    read(encode({"inACTCombat": inACTCombat, "inGameCombat": inGameCombat, "type": "InCombat"}))
  | _ => None
  }

let fromLog = (reading: LogInput.read) => {
  let derived = fromObservation(reading.parsed)
  let messages = derived->Option.mapOr([], message => [message])
  // Display records have no pipe-delimited field list to put in a LogLine event.
  switch reading.record {
  | Some(record) if record.format == ProtocolLogReader.Network =>
    let fields = freeze(record.raw->String.split("|"))
    let event = freeze({line: fields, rawLine: record.raw, eventType: "LogLine"})
    let logLine = freeze({event: lineEvent(event), raw: encode(event)})
    switch derived {
    | Some(message) if message.event.eventType == "InCombat" =>
      // The producer writes line 260 before notifying its separate combat event listeners.
      messages->Array.unshift(logLine)
    | _ => messages->Array.push(logLine)
    }
  | _ => ()
  }
  freeze(messages)
}

type api = {
  fromLog: LogInput.read => array<message>,
  fromObservation: LogInput.parsed => option<message>,
  read: string => option<message>,
}
let overlayInput: api = {fromLog, fromObservation, read}

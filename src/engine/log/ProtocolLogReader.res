open LogLineDefinitions
type format = | @as("network") Network | @as("parsed") Parsed
type header = {definition: definition, format: format, time: string, values: array<string>}
type rejected = Ignore | InvalidRecord(string)

type recordData = {
  fields: dict<string>,
  format: format,
  kind: string,
  lineType: string,
  messageType: string,
  raw: string,
  rawFields: array<string>,
  repeating: array<array<string>>,
  time: string,
}

@tag("kind")
type parseResult =
  | @as("event") Event({event: recordData})
  | @as("ignored") Ignored({reason?: string})
  | @as("invalid") Invalid({reason: string})

@val @scope("Object") external freeze: 'value => 'value = "freeze"
@val @scope("Number") external parseInteger: (string, int) => float = "parseInt"
@val external number: string => float = "Number"
@val external decimal: float => string = "String"
@get external groups: RegExp.Result.t => option<dict<string>> = "groups"

// The ACT writer emits literal 0 when its hash provider is unavailable.
let checksum = /^(?:0|[0-9a-f]{16}|[0-9a-f]{32})$/i
let parsedHeader = /^\[(?<clock>[^\]]*)\] (?<message>\S+) (?<type>[0-9a-fA-F]+)(?::(?<body>[\s\S]*))?$/

// Original trailing text can contain delimiters, including echo text and RSV substitutions.
let trailingText = Set.fromArray([
  "GameLog",
  "ChangeZone",
  "ParserInfo",
  "ProcessInfo",
  "Debug",
  "Version",
  "Error",
  "RSVData",
  "Countdown",
  "CountdownCancel",
])

let isTextField = (definition, textPositions, position) =>
  switch definition.repetition {
  | Some(repeating)
    if definition.name == "CombatantMemory" && position >= repeating.startingIndex =>
    mod(position - repeating.startingIndex, repeating.names->Array.length) != 0
  | _ => textPositions->Set.has(position)
  }

let splitParsed = (body, definition) => {
  let textPositions =
    definition.indexes
    ->Dict.toArray
    ->Array.filterMap(((name, index)) => name == "ability" || name == "effect" ? Some(index) : None)
    ->Set.fromArray
  let values = []
  let start = ref(0)
  for index in 0 to body->String.length - 1 {
    if body->String.get(index) == Some(":") {
      let position = values->Array.length + 2
      let insideText =
        isTextField(definition, textPositions, position) && body->String.get(index + 1) == Some(" ")
      if !insideText {
        values->Array.push(body->String.slice(~start=start.contents, ~end=index))
        start := index + 1
      }
    }
  }
  values->Array.push(body->String.slice(~start=start.contents))
  values
}

let readDisplay = line =>
  switch parsedHeader->RegExp.exec(line)->Option.flatMap(groups) {
  | None => Error(Ignore)
  | Some(groups) =>
    let code = groups->Dict.get("type")->Option.getOr("")
    let clock = groups->Dict.get("clock")->Option.getOr("")
    let time = "[" ++ clock ++ "]"
    let lineType = parseInteger(code, 16)->decimal->String.padStart(2, "0")
    switch LogLineDefinitions.lookup(lineType) {
    | None => Error(Ignore)
    | Some(definition) =>
      switch groups->Dict.get("body") {
      | Some(body)
        if groups->Dict.get("message") == Some(definition.messageType) &&
          ZodSchema.safeParse(LogWireFields.parsedTime, time).data->Option.isSome =>
        // Retain embedded punctuation only in the producer's text slots.
        let values = [code, time]->Array.concat(splitParsed(body, definition))
        Ok({definition, format: Parsed, time, values})
      | _ => Error(InvalidRecord("Invalid display record header"))
      }
    }
  }

let readNetwork = line => {
  let lineType = line->String.splitAtMost("|", ~limit=1)->Array.get(0)->Option.getOr("")
  switch LogLineDefinitions.lookup(lineType) {
  | None => Error(Ignore)
  | Some(definition) =>
    let parts = line->String.split("|")
    let time = parts->Array.get(1)
    let hashIsValid =
      parts
      ->Array.get(parts->Array.length - 1)
      ->Option.mapOr(false, word => checksum->RegExp.test(word))
    if hashIsValid && ZodSchema.safeParse(LogWireFields.networkTime, time).data->Option.isSome {
      Ok({
        definition,
        format: Network,
        time: time->Option.getOr(""),
        values: parts->Array.slice(~end=-1),
      })
    } else {
      Error(InvalidRecord("Invalid network timestamp or checksum shape"))
    }
  }
}

let fields = (definition, values) => {
  let entries = definition.indexes->Dict.toArray
  let missing =
    entries->Array.find(((_, index)) =>
      definition.firstOptionalField->Option.mapOr(true, start => index < start) &&
        Option.isNone(values->Array.get(index))
    )
  switch missing {
  | Some((name, _)) => Error("Missing required field: " ++ name)
  | None =>
    Ok(
      entries
      ->Array.filterMap(((name, index)) =>
        values->Array.get(index)->Option.map(value => (name, value))
      )
      ->Dict.fromArray
      ->freeze,
    )
  }
}

let readRepeating = (definition, values) => {
  let groups = []
  switch definition.repetition {
  | None => Ok(freeze(groups))
  | Some(repeating) =>
    let tail = values->Array.slice(~start=repeating.startingIndex)
    let invalidWords = if definition.name == "PacketDump" {
      // FormatByteArray terminates each complete word with a separator before the checksum.
      tail->Array.pop != Some("") || tail->Array.some(word => !RegExp.test(/^[0-9a-f]{8}$/i, word))
    } else {
      false
    }
    let width = repeating.names->Array.length
    let length = tail->Array.length
    if invalidWords {
      Error("Invalid packet dump words or terminator")
    } else if mod(length, width) != 0 {
      Error("Incomplete repeating field group")
    } else {
      for group in 0 to length / width - 1 {
        let start = group * width
        groups->Array.push(tail->Array.slice(~start, ~end=start + width)->freeze)
      }
      Ok(freeze(groups))
    }
  }
}

let validParty = values => {
  let count = values->Array.get(2)->Option.getOr("")
  let size = number(count)
  let length = values->Array.length
  // The full list can contain alliance members beyond the reported party count.
  RegExp.test(/^\d+$/, count) && size <= 24.0 && length->Int.toFloat >= 3.0 +. size && length <= 27
}

let normalize = (line, header) => {
  let {definition, format, time, values: original} = header
  let last =
    definition.indexes->Dict.valuesToArray->Array.reduce(0, (last, index) => max(last, index))
  let values = if trailingText->Set.has(definition.name) && original->Array.length > last + 1 {
    let delimiter = format == Parsed ? ":" : "|"
    let trailing = original->Array.slice(~start=last)->Array.join(delimiter)
    original->Array.slice(~start=0, ~end=last)->Array.concat([trailing])
  } else {
    original
  }
  switch fields(definition, values) {
  | Error(reason) => Invalid({reason: reason})
  | Ok(_) if definition.name == "PlayerStats" && values->Array.length != last + 1 =>
    // Shifted stat layouts can give a number the wrong meaning.
    Invalid({reason: "Player stat field count does not match the current producer"})
  | Ok(fields) =>
    switch readRepeating(definition, values) {
    | Error(reason) => Invalid({reason: reason})
    | Ok(_) if definition.name == "PartyList" && !validParty(values) =>
      Invalid({reason: "Party count or member list is outside the producer bounds"})
    | Ok(repeating) =>
      let event = {
        fields,
        format,
        kind: definition.name,
        lineType: definition.lineType,
        messageType: definition.messageType,
        raw: line,
        rawFields: freeze(original),
        repeating,
        time,
      }
      Event({event: freeze(event)})
    }
  }
}

let parse = line =>
  switch line->String.startsWith("[") ? readDisplay(line) : readNetwork(line) {
  | Error(Ignore) => Ignored({})
  | Error(InvalidRecord(reason)) => Invalid({reason: reason})
  | Ok(header) => normalize(line, header)
  }

type observation = {kind: string, lineType: string, messageType: string, time: string}

let observationHeader = ({kind, lineType, messageType, time}: recordData): observation => {
  kind,
  lineType,
  messageType,
  time,
}

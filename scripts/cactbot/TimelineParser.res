type tokenKind = Quoted | Object | Word
type token = {kind: tokenKind, text: string}
type pending = {original: string, tokens: result<array<token>, string>}
type literals = Map.t<string, result<StaticSource.file, JsError.t>>
type signal = {kind: string, fields: dict<array<string>>}
@unboxed
type target = Label(string) | Time(float)
type jumpKind = | @as("jump") Jump | @as("forcejump") ForceJump
type jump = {kind: jumpKind, target: target}
type eventKind = | @as("event") Observation
type eventFields = {
  ...StaticSource.location,
  mutable id: string,
  atMs: float,
  name: string,
  mutable durationMs: float,
  mutable beforeMs: float,
  mutable afterMs: float,
  mutable signal: option<signal>,
  mutable jump: option<jump>,
  mutable visible: bool,
  original: string,
}
type event = {...eventFields, kind: eventKind}
@tag("kind")
type row =
  | @as("event") Event({...eventFields})
  | @as("hide") Hide({...StaticSource.location, name: string, original: string})
  | @as("label") Marker({...StaticSource.location, name: string, atMs: float, original: string})
type diagnostic = {...StaticSource.location, reason: string, implementation: string}
type parsed = {rows: array<row>, diagnostics: array<diagnostic>}
@unboxed type signalField = Scalar(string) | Alternatives(array<string>)
type window = {beforeMs: float, afterMs: float}

@val external number: string => float = "Number"
@val external decimal: float => string = "String"
@val @scope("Math") external round: float => float = "round"
external row: event => row = "%identity"
external event: row => event = "%identity"

let quotedEnd = (text, start) => {
  let quote = text->String.get(start)
  let index = ref(start + 1)
  let end = ref(None)
  while index.contents < text->String.length && Option.isNone(end.contents) {
    let character = text->String.get(index.contents)
    if character == Some("\\") {
      index := index.contents + 2
    } else {
      if character == quote {
        end := Some(index.contents + 1)
      }
      index := index.contents + 1
    }
  }
  switch end.contents {
  | Some(end) => end
  | None => JsError.throwWithMessage("Unterminated quoted text")
  }
}

let objectEnd = (text, start) => {
  let index = ref(start)
  let depth = ref(0)
  let end = ref(None)
  while index.contents < text->String.length && Option.isNone(end.contents) {
    switch text->String.get(index.contents) {
    | Some("\"" | "'") => index := quotedEnd(text, index.contents)
    | character =>
      if character == Some("{") {
        depth := depth.contents + 1
      } else if character == Some("}") {
        depth := depth.contents - 1
        if depth.contents == 0 {
          end := Some(index.contents + 1)
        }
      }
      index := index.contents + 1
    }
  }
  switch end.contents {
  | Some(end) => end
  | None => JsError.throwWithMessage("Unterminated sync object")
  }
}

let whitespace = /\s/
let word = /^[^\s#]+/
let tokenize = text => {
  let tokens: array<token> = []
  let index = ref(0)
  while index.contents < text->String.length && text->String.get(index.contents) != Some("#") {
    switch text->String.get(index.contents) {
    | Some(character) if whitespace->RegExp.test(character) => index := index.contents + 1
    | Some("\"" | "'" | "{") =>
      let start = index.contents
      let isObject = text->String.get(start) == Some("{")
      let end = isObject ? objectEnd(text, start) : quotedEnd(text, start)
      tokens->Array.push({
        kind: isObject ? Object : Quoted,
        text: text->String.slice(~start, ~end),
      })
      index := end
    | _ =>
      let word =
        word
        ->RegExp.exec(text->String.slice(~start=index.contents))
        ->Option.map(RegExp.Result.fullMatch)
        ->Option.getOrThrow
      tokens->Array.push({kind: Word, text: word})
      index := index.contents + String.length(word)
    }
  }
  tokens
}

let readLiteral = (literals: literals, text) =>
  switch literals->Map.get(text) {
  | Some(Ok(file)) => StaticSource.literalFromFile(file)
  | Some(Error(error)) => JsError.throw(error)
  | None => JsError.throwWithMessage("Expected a static timeline literal")
  }

open ZodSchema

let requiredText = text()->minText(1)
let duration = finiteNumber()->integral->nonnegativeFloat->maxFloat(10_000_000_000_000.0)
let signalFields: t<dict<signalField>> = record(
  requiredText,
  union([variant(text()), variant(text()->array->minItems(1))]),
)
let textToken = (token, literals) =>
  switch token {
  | Some({kind: Quoted, text}) => parse(requiredText, readLiteral(literals, text))
  | _ => JsError.throwWithMessage("Expected quoted event or label text")
  }
let rawToken = token => token->Option.map(token => token.text)
let milliseconds = text =>
  switch text {
  | Some(text) if /^\d+(?:\.\d0*)?$/->RegExp.test(text) =>
    parse(duration, round(number(text) *. 1000.0))
  | text =>
    JsError.throwWithMessage(
      "Time must be nonnegative seconds in tenths: " ++ text->Option.getOr("missing"),
    )
  }

let parseSignal = (kind, token, literals): signal =>
  switch token {
  | Some({kind: Object, text}) if /^[A-Za-z][A-Za-z0-9]*$/->RegExp.test(kind) =>
    let fields =
      parse(signalFields, readLiteral(literals, text))
      ->Dict.toArray
      ->Array.map(((key, value)) => (
        key,
        switch value {
        | Scalar(value) => [value]
        | Alternatives(values) => values
        },
      ))
      ->Dict.fromArray
    if fields->Dict.get("id")->Option.mapOr(false, ids => ids->Array.includes("TODO")) {
      JsError.throwWithMessage(
        "Placeholder sync ID TODO: verify the ID or author a forecast without this sync",
      )
    }
    {kind, fields}
  | _ => JsError.throwWithMessage("Unsupported timeline command or legacy sync: " ++ kind)
  }

let parseWindow = (text): window =>
  switch text->Option.mapOr([], text => text->String.split(",")) {
  | [before, after] => {beforeMs: milliseconds(Some(before)), afterMs: milliseconds(Some(after))}
  | [symmetric] =>
    let half = milliseconds(Some(symmetric)) /. 2.0
    if Float.mod(half, 100.0) != 0.0 {
      JsError.throwWithMessage("A symmetric window needs half-widths representable in KDL tenths")
    }
    {beforeMs: half, afterMs: half}
  | _ => JsError.throwWithMessage("Expected window before,after or window seconds")
  }

let eventOptions = (event: event, tokens, literals) => {
  let seen = Set.make()
  let index = ref(0)
  while index.contents < tokens->Array.length {
    let name = tokens->Array.get(index.contents)->rawToken->Option.getOr("")
    let value = tokens->Array.get(index.contents + 1)
    if seen->Set.has(name) {
      JsError.throwWithMessage("Duplicate timeline command: " ++ name)
    }
    seen->Set.add(name)->ignore
    switch name {
    | "duration" => event.durationMs = milliseconds(rawToken(value))
    | "window" =>
      let window = parseWindow(rawToken(value))
      event.beforeMs = window.beforeMs
      event.afterMs = window.afterMs
    | "jump" | "forcejump" =>
      if Option.isSome(event.jump) {
        JsError.throwWithMessage("An event cannot have multiple jumps")
      }
      let target = switch value {
      | Some({kind: Quoted}) => Label(textToken(value, literals))
      | _ => Time(milliseconds(rawToken(value)))
      }
      event.jump = Some({kind: name == "jump" ? Jump : ForceJump, target})
    | _ =>
      if Option.isSome(event.signal) {
        JsError.throwWithMessage("An event cannot have multiple sync objects")
      }
      event.signal = Some(parseSignal(name, value, literals))
    }
    index := index.contents + 2
  }
  if Option.isNone(event.signal) && (seen->Set.has("window") || Option.isSome(event.jump)) {
    JsError.throwWithMessage("Window and jump modifiers require a sync object")
  }
}

let eventId = (name, atMs) => {
  let slug =
    name
    ->String.toLowerCase
    ->String.replaceRegExp(/[^a-z0-9]+/g, "-")
    ->String.replaceRegExp(/^-|-$/g, "")
  (slug == "" ? "event" : slug) ++ "-" ++ decimal(atMs /. 100.0)
}

let parseRow = (location: StaticSource.location, original, tokens, literals) => {
  let count = tokens->Array.length
  let token = index => tokens->Array.get(index)
  switch (count, rawToken(token(0))) {
  | (0, _) => None
  | (2, Some("hideall")) =>
    Some(
      Hide({
        path: location.path,
        line: location.line,
        name: textToken(token(1), literals),
        original,
      }),
    )
  | (_, first) =>
    let atMs = milliseconds(first)
    if count == 3 && rawToken(token(1)) == Some("label") {
      Some(
        Marker({
          path: location.path,
          line: location.line,
          name: textToken(token(2), literals),
          atMs,
          original,
        }),
      )
    } else {
      let name = textToken(token(1), literals)
      let event: event = {
        path: location.path,
        line: location.line,
        kind: Observation,
        id: eventId(name, atMs),
        atMs,
        name,
        durationMs: 0.0,
        beforeMs: 2500.0,
        afterMs: 2500.0,
        signal: None,
        jump: None,
        visible: true,
        original,
      }
      eventOptions(event, tokens->Array.slice(~start=2), literals)
      Some(row(event))
    }
  }
}

let parseLiterals = lines => {
  let sources = Map.make()
  lines->Array.forEach(line =>
    switch line.tokens {
    | Error(_) => ()
    | Ok(tokens) =>
      tokens->Array.forEach(token => {
        if token.kind != Word {
          sources->Map.set(token.text, "const value = (" ++ token.text ++ ");")
        }
      })
    }
  )
  // Share the compiler session while isolating syntax diagnostics to each literal.
  StaticSource.parseSources(sources)
}

let finalize = rows => {
  let hidden =
    rows
    ->Array.filterMap(row =>
      switch row {
      | Hide({name}) => Some(name)
      | _ => None
      }
    )
    ->Set.fromArray
  let ids = Map.make()
  rows->Array.forEach(row =>
    switch row {
    | Event(_) =>
      let event = event(row)
      let count = ids->Map.get(event.id)->Option.getOr(0) + 1
      ids->Map.set(event.id, count)
      event.visible = !Set.has(hidden, event.name)
      if count != 1 {
        event.id = event.id ++ "-" ++ Int.toString(count)
      }
    | _ => ()
    }
  )
}

let implementation = "Extend the timeline grammar or replace a legacy raw-log regex with an explicit canonical signal. Preserve timing precision and every condition; add a parser fixture before enabling conversion."

let parseTimeline = ({path, source}: StaticSource.source): parsed => {
  let lines =
    source
    ->String.splitByRegExp(/\r?\n/)
    ->Array.keepSome
    ->Array.map(original => {
      let tokens = try Ok(tokenize(original)) catch {
      | error => Error(StaticSource.errorText(error))
      }
      {original, tokens}
    })
  let literals = parseLiterals(lines)
  let rows = []
  let diagnostics = []
  lines->Array.forEachWithIndex((line, index) => {
    let location: StaticSource.location = {path, line: index + 1}
    let parsed = switch line.tokens {
    | Error(reason) => Error(reason)
    | Ok(tokens) =>
      try Ok(parseRow(location, line.original, tokens, literals)) catch {
      | error => Error(StaticSource.errorText(error))
      }
    }
    switch parsed {
    | Ok(Some(row)) => rows->Array.push(row)
    | Ok(None) => ()
    | Error(reason) => diagnostics->Array.push({path, line: index + 1, reason, implementation})
    }
  })
  finalize(rows)
  {rows, diagnostics}
}

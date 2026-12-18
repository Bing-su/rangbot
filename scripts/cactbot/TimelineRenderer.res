module Source = TimelineParser
module Lower = TimelineLowering
module Inspect = CactbotInspect

type strings = dict<string>
type replacement = {replaceSync: strings, replaceText: strings}
type locale = {locale: string, ...replacement}
type rendered = {kdl: string, english: string, korean: string, sourceMap: string}
type sourceInfo = {...StaticSource.location, original: string}
type mapping = {
  ...sourceInfo,
  disposition: string,
  eventId: string,
  sourceTimeMs?: float,
  visible?: bool,
  durationMs?: float,
}
type loopMapping = {
  startMs: float,
  everyMs: float,
  sourceTargetMs: float,
  sourceJumpMs: float,
  headEvent: string,
  reason: string,
}
type report = {unchecked: array<string>, loop: array<loopMapping>, rows: array<mapping>}
type catalogFile = {messages: strings, names: strings, timeline: strings}

@module("smol-toml") external stringify: 'value => string = "stringify"
@val @scope("JSON") external json: 'value => string = "stringify"
@send external toFixed: (float, int) => string = "toFixed"
external info: Source.row => sourceInfo = "%identity"

let replacements = {
  open ZodSchema
  let empty = Dict.make()
  let fields = record(text(), text())->default(empty)
  let locale: t<locale> = object({"locale": text(), "replaceSync": fields, "replaceText": fields})
  locale->array
}
let empty = (): replacement => {replaceSync: Dict.make(), replaceText: Dict.make()}
let readReplacement = fields =>
  switch fields->Array.find(field => Inspect.info(field).name == "timelineReplace") {
  | None => empty()
  | Some(Inspect.Literal({value})) =>
    let korean = ZodSchema.parse(replacements, value)->Array.filter(locale => locale.locale == "ko")
    switch korean {
    | [] => empty()
    | [locale] => {replaceSync: locale.replaceSync, replaceText: locale.replaceText}
    | _ =>
      JsError.throwWithMessage(
        "Duplicate Korean timeline replacement maps require a reviewed composition order",
      )
    }
  | Some(field) =>
    let field = Inspect.info(field)
    JsError.throwWithMessage(
      field.path ++
      ":" ++
      Int.toString(
        field.line,
      ) ++ ": timelineReplace requires literal maps. Resolve computed replacements explicitly before lowering.",
    )
  }

let seconds = milliseconds => toFixed(milliseconds /. 1000.0, 1)
let hasPattern = value => /[.*+?^${}()|[\]\\]/->RegExp.test(value)
let reservedProperties = Set.fromArray(["at", "before", "after", "from", "resume-at"])
let signalLines = (role, signal: Source.signal, timing) => {
  let properties = []
  let children = []
  signal.fields
  ->Dict.toArray
  ->Array.forEach(((field, patterns)) => {
    let kind = patterns->Array.some(hasPattern) ? "regex" : "field"
    switch patterns {
    | [value] if kind == "field" && !Set.has(reservedProperties, field) =>
      let key = /^[A-Za-z][A-Za-z0-9_-]*$/->RegExp.test(field) ? field : json(field)
      properties->Array.push(key ++ "=" ++ json(value))
    | _ =>
      let values = patterns->Array.map(json)->Array.join(" ")
      children->Array.push(kind ++ " " ++ json(field) ++ " " ++ values)
    }
  })
  let attributes = properties->Array.length == 0 ? "" : " " ++ properties->Array.join(" ")
  let header = role ++ " " ++ json(signal.kind) ++ timing ++ attributes
  children->Array.length == 0
    ? [header]
    : [header ++ " {"]
      ->Array.concat(children->Array.map(line => "    " ++ line))
      ->Array.concat(["}"])
}

let renderEvent = (event: Source.event, origin) => {
  let at = seconds(event.atMs -. origin)
  let duration = event.durationMs == 0.0 ? "" : " duration=" ++ seconds(event.durationMs)
  let visible = event.visible ? "" : " visible=#false"
  let header =
    "event " ++ json(event.id) ++ " " ++ at ++ " name=" ++ json(event.name) ++ duration ++ visible
  switch event.signal {
  | None => [header]
  | Some(signal) =>
    let defaultWindow = TimelineTime.defaultWindowMs
    let timing =
      event.beforeMs == defaultWindow && event.afterMs == defaultWindow
        ? ""
        : " before=" ++ seconds(event.beforeMs) ++ " after=" ++ seconds(event.afterMs)
    [header ++ " {"]
    ->Array.concat(signalLines("sync", signal, timing)->Array.map(line => "    " ++ line))
    ->Array.concat(["}"])
  }
}

let renderDocument = (timeline: Lower.lowered, options: Lower.options) => {
  let start =
    timeline.start.signal->Option.getOrThrow(
      ~message="Lowered lifecycle must retain its start signal",
    )
  let lines = [
    "// Conversion draft from bun run import:cactbot; review before adapting for Rangbot.",
    "timeline 2 " ++ json(options.title) ++ " {",
  ]
  let append = (indent, block) => block->Array.forEach(line => lines->Array.push(indent ++ line))
  append("    ", signalLines("start", start, ""))
  timeline.wipe
  ->Option.flatMap(event => event.signal)
  ->Option.forEach(wipe => append("    ", signalLines("wipe", wipe, "")))
  append("", ["    phase \"fight\" {", "        step \"main\" {"])
  append("            ", signalLines("enter", start, ""))
  timeline.opening->Array.forEach(event => append("            ", renderEvent(event, 0.0)))
  timeline.loop->Option.forEach(loop => {
    lines->Array.push(
      "            loop \"cycle\" start=" ++
      seconds(loop.startMs) ++
      " every=" ++
      seconds(loop.everyMs) ++ " {",
    )
    loop.events->Array.forEach(event =>
      append("                ", renderEvent(event, loop.startMs))
    )
    lines->Array.push("            }")
  })
  lines->Array.concat(["        }", "    }", "}", ""])->Array.join("\n")
}

let eventMapping = (timeline: Lower.lowered, event: Source.event) => {
  let loop = timeline.loop
  let terminal = loop->Option.mapOr(false, loop => event === loop.terminal)
  let repeated = terminal || loop->Option.mapOr(false, loop => loop.events->Array.includes(event))
  if timeline.wipe->Option.mapOr(false, wipe => event === wipe) {
    ("", "wipe")
  } else {
    let (key, disposition) = switch loop {
    | Some(loop) if terminal => (loop.head.id, "next-loop-head")
    | _ => (event.id, "event")
    }
    let prefix = repeated ? "fight/main/loop/cycle/" : "fight/main/"
    (key == "" ? "" : prefix ++ key, disposition)
  }
}

let sourceMapping = (timeline: Lower.lowered): report => {
  let loop = timeline.loop->Option.mapOr([], loop => [
    {
      startMs: loop.startMs,
      everyMs: loop.everyMs,
      sourceTargetMs: loop.head.atMs,
      sourceJumpMs: loop.terminal.atMs,
      headEvent: "fight/main/loop/cycle/" ++ loop.head.id,
      reason: "Quiet seam activates the loop one authored tick before the full head sync window; terminal duplicate aliases the next head occurrence.",
    },
  ])
  let rows = timeline.rows->Array.map((row): mapping => {
    let {path, line, original} = info(row)
    switch row {
    | Source.Event(_) =>
      let event = Source.event(row)
      let (eventId, disposition) = eventMapping(timeline, event)
      {
        path,
        line,
        original,
        disposition,
        eventId,
        sourceTimeMs: event.atMs,
        visible: event.visible,
        durationMs: event.durationMs,
      }
    | Source.Hide(_) => {path, line, original, disposition: "hide", eventId: ""}
    | Source.Marker(_) => {path, line, original, disposition: "label", eventId: ""}
    }
  })
  {unchecked: TimelineDocument.unchecked, loop, rows}
}

let catalogs = (replacement: replacement) => {
  let english: catalogFile = {
    messages: Dict.make(),
    names: replacement.replaceSync->Dict.keysToArray->Array.map(key => (key, "$&"))->Dict.fromArray,
    timeline: Dict.make(),
  }
  let korean: catalogFile = {
    messages: Dict.make(),
    names: replacement.replaceSync,
    timeline: replacement.replaceText,
  }
  (stringify(english), stringify(korean))
}

let renderTimeline = (timeline, options, triggerFields): rendered => {
  let (english, korean) = catalogs(readReplacement(triggerFields))
  let kdl = renderDocument(timeline, options)
  let localized = [ContentCatalog.read(english), ContentCatalog.read(korean)]
  let compiled = TimelineTranslations.resolveTimelineTranslations(kdl, localized)
  let document = TimelineDocument.read(Compiled(compiled))
  let input = TimelineInput.inspect(document)
  let labels =
    TimelinePlan.definitions(document)->Array.filterMap(event =>
      event.visible ? Some(event.name) : None
    )
  [("en", english), ("ko", korean)]->Array.forEach(((locale, source)) => {
    let conflicts = ContentRuntime.content.inspectRules(
      ContentCatalog.read(source),
      TranslationRules.Timeline,
      labels,
    )
    if conflicts->Array.length > 0 {
      JsError.throwWithMessage(
        "Conflicting timeline translations in " ++ locale ++ ": " ++ json(conflicts),
      )
    }
  })
  if input.diagnostics->Array.length > 0 {
    JsError.throwWithMessage(
      "Unavailable timeline inputs: " ++
      json(
        input.diagnostics,
      ) ++ ". Implement the canonical parser/producer fields or keep this timeline offline; never discard unsupported predicates.",
    )
  }
  {kdl, english, korean, sourceMap: stringify(sourceMapping(timeline))}
}

let convertTimeline = (source, triggerSource, options) => {
  let lowered = Lower.lowerTimeline(Source.parseTimeline(source), options)
  switch lowered.timeline {
  | None =>
    JsError.throwWithMessage(
      lowered.diagnostics
      ->Array.map(diagnostic =>
        diagnostic.path ++
        ":" ++
        Int.toString(diagnostic.line) ++
        ": " ++
        diagnostic.reason ++
        "\nImplementation: " ++
        diagnostic.implementation
      )
      ->Array.join("\n"),
    )
  | Some(timeline) =>
    let triggers = Inspect.inspectTriggers(StaticSource.parseSource(triggerSource))
    renderTimeline(timeline, options, triggers.fields)
  }
}

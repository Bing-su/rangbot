type field = ZodSchema.t<unknown>

@module("../log/LogFields.res.js") external fieldOf: (string, string) => option<field> = "fieldOf"
@module("../log/LogFields.res.js")
external sameLiteral: (option<field>, string, string) => bool = "sameLiteral"
let hexWidth = field => field->Option.flatMap(LogHexSchema.width)

let signalField = (kind, key) =>
  switch kind {
  | "Ability" | "StartsUsing" => fieldOf(kind, key == "id" ? "abilityId" : key)
  | "HeadMarker" => fieldOf("headMarker", key == "id" ? "markerId" : key)
  | "ChangeZone" => fieldOf("zone", key == "id" ? "zoneId" : key)
  | _ => fieldOf(kind, key)
  }

let sameSignalLiteral = (kind, key, left, right) => sameLiteral(signalField(kind, key), left, right)

let compileSignalPattern = (source, ignoreCase): HexFields.pattern =>
  RegExp.fromString("^(?:" ++ source ++ ")(?![\\s\\S])", ~flags=ignoreCase ? "i" : "")

@val external number: string => float = "Number"
@get_index external repetitionCount: (RegExp.Result.t, @as(1) _) => option<string> = ""

// A large repetition falls back to conservative overlap without creating a padded sample.
let maximumSampleWidth = 1024.0

let rec widthOfAlternative = (regex, alternative, offset, width) =>
  switch regex->RegExp.exec(alternative) {
  | None if offset == alternative->String.length => Some(width->Float.toInt)
  | Some(atom) if atom->RegExp.Result.index == offset =>
    let repetitions = atom->repetitionCount->Option.mapOr(1.0, number)
    let width = width +. repetitions
    if width > maximumSampleWidth {
      None
    } else {
      widthOfAlternative(
        regex,
        alternative,
        offset + atom->RegExp.Result.fullMatch->String.length,
        width,
      )
    }
  | _ => None
  }

let fixedHexPatternWidths = source => {
  let unanchored = source->String.replaceRegExp(/^\^|\$$/g, "")
  let body = if unanchored->String.startsWith("(") && unanchored->String.endsWith(")") {
    let start = unanchored->String.startsWith("(?:") ? 3 : 1
    unanchored->String.slice(~start, ~end=-1)
  } else {
    unanchored
  }
  let widths = Set.make()
  let supported =
    body
    ->String.split("|")
    ->Array.every(alternative => {
      let hexAtom = /(?:[0-9A-F]|\[[0-9A-F-]+\])(?:\{(\d+)\})?/gi
      switch widthOfAlternative(hexAtom, alternative, 0, 0.0) {
      | Some(width) =>
        widths->Set.add(width)
        true
      | None => false
      }
    })
  supported ? Some(widths->Set.values->Array.fromIterator) : None
}

let patternMayMatchLiteral = (kind, key, literal, pattern, ignoreCase) => {
  if Option.isNone(hexWidth(signalField(kind, key))) || !RegExp.test(HexFields.hexDigits, literal) {
    compileSignalPattern(pattern, ignoreCase)->RegExp.test(literal)
  } else {
    // Hex values match all zero-padded spellings and casings. An unknown width cannot prove disjointness.
    switch fixedHexPatternWidths(pattern) {
    | None => true
    | Some(widths) =>
      let regex = compileSignalPattern(pattern, true)
      let canonical = HexFields.hexKey(literal)
      widths->Array.some(width =>
        canonical->String.length <= width &&
          regex->RegExp.test(canonical->String.padStart(width, "0"))
      )
    }
  }
}

type matchField = TimelineScopes.condition

type weakCache
@new external weakCache: unit => weakCache = "WeakMap"
@send external getPatterns: (weakCache, matchField) => option<array<HexFields.pattern>> = "get"
@send external rememberPatterns: (weakCache, matchField, array<HexFields.pattern>) => unit = "set"

let compiledFields = weakCache()
@val @scope("Object") external hasField: (dict<'value>, string) => bool = "hasOwn"

type observation = {kind: string, fields: dict<string>}

let matchingPatterns = (selector, values, ignoreCase, value) => {
  let compiled = switch compiledFields->getPatterns(selector) {
  | Some(patterns) => patterns
  | None =>
    let patterns =
      values->Array.map(pattern => compileSignalPattern(pattern, ignoreCase == Some(true)))
    compiledFields->rememberPatterns(selector, patterns)
    patterns
  }
  compiled->Array.some(pattern => pattern->RegExp.test(value))
}

let matches = (signal: TimelineScopes.signal, observation: observation) =>
  signal.kind == observation.kind &&
    signal.fields
    ->Dict.toArray
    ->Array.every(((key, selector)) => {
      if !hasField(observation.fields, key) {
        false
      } else {
        switch observation.fields->Dict.get(key) {
        | None => false
        | Some(value) =>
          switch selector {
          | TimelineScopes.Literal({values}) =>
            values->Array.some(term => sameSignalLiteral(signal.kind, key, term, value))
          | TimelineScopes.Regex({values, ?ignoreCase}) =>
            matchingPatterns(selector, values, ignoreCase, value)
          }
        }
      }
    })

let getField = (fields, name) => hasField(fields, name) ? fields->Dict.get(name) : None

let hasRegex = fields =>
  fields
  ->Dict.valuesToArray
  ->Array.some(selector =>
    switch selector {
    | TimelineScopes.Regex(_) => true
    | TimelineScopes.Literal(_) => false
    }
  )

let literalOverlap = (left: TimelineScopes.signal, right: TimelineScopes.signal) => {
  let fields = left.fields
  let others = right.fields
  left.kind == right.kind &&
  !hasRegex(fields) &&
  !hasRegex(others) &&
  fields
  ->Dict.toArray
  ->Array.every(((key, selector)) =>
    switch (selector, getField(others, key)) {
    | (_, None) => true
    | (
        TimelineScopes.Literal({values: leftValues}),
        Some(TimelineScopes.Literal({values: rightValues})),
      ) =>
      leftValues->Array.some(value =>
        rightValues->Array.some(term => sameSignalLiteral(left.kind, key, term, value))
      )
    | _ => false
    }
  )
}

let fieldAccepts = (kind, key, selector, value) =>
  switch selector {
  | TimelineScopes.Literal({values}) =>
    values->Array.some(term => sameSignalLiteral(kind, key, term, value))
  | TimelineScopes.Regex({values, ?ignoreCase}) =>
    values->Array.some(pattern =>
      patternMayMatchLiteral(kind, key, value, pattern, ignoreCase == Some(true))
    )
  }

let signalsMayOverlap = (left: TimelineScopes.signal, right: TimelineScopes.signal) => {
  let others = right.fields
  left.kind == right.kind &&
    left.fields
    ->Dict.toArray
    ->Array.every(((key, selector)) =>
      switch (selector, getField(others, key)) {
      | (_, None) => true
      | (TimelineScopes.Literal({values}), Some(other)) =>
        values->Array.some(value => fieldAccepts(left.kind, key, other, value))
      | (other, Some(TimelineScopes.Literal({values}))) =>
        values->Array.some(value => fieldAccepts(left.kind, key, other, value))
      // Two regexes may intersect. A different field can still prove the signals disjoint.
      | (TimelineScopes.Regex(_), Some(TimelineScopes.Regex(_))) => true
      }
    )
}

let hasSelector = (signal: TimelineScopes.signal, key) =>
  Option.isSome(getField(signal.fields, key))

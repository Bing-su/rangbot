// A host filter must accept every spelling that can match one execution in a target batch.
type kindSet = Set.t<string>
type vocabulary = Map.t<string, kindSet>

type reason =
  | @as("unsupported-kind") UnsupportedKind
  | @as("unsupported-field") UnsupportedField
  | @as("unsupported-chat-filter") UnsupportedChatFilter

type diagnostic = {kind: string, field: option<string>, reason: reason}

type abilityPattern = {source: string, widths: array<int>, ignoreCase: bool}
type abilityExecutionFilter = {
  abilityIds: kindSet,
  sourceIds: kindSet,
  patterns: array<abilityPattern>,
}

type patternCache
@new external makeCache: unit => patternCache = "WeakMap"
@send external cached: (patternCache, abilityPattern) => option<HexFields.pattern> = "get"
@send external remember: (patternCache, abilityPattern, HexFields.pattern) => unit = "set"
let abilityRegexes = makeCache()

let matchesAbility = (pattern, abilityId) => {
  let regex = switch abilityRegexes->cached(pattern) {
  | Some(regex) => regex
  | None =>
    let regex = TimelineSignal.compileSignalPattern(pattern.source, pattern.ignoreCase)
    abilityRegexes->remember(pattern, regex)
    regex
  }
  // Each supported width identifies one zero-padded spelling of the ability.
  pattern.widths->Array.some(width =>
    abilityId->String.length <= width && regex->RegExp.test(abilityId->String.padStart(width, "0"))
  )
}

let tracksAbilityExecution = (filter, sourceId, abilityId) =>
  switch filter {
  | None => true
  | Some(filter) =>
    filter.abilityIds->Set.has(abilityId) ||
    filter.sourceIds->Set.has(sourceId) ||
    filter.patterns->Array.some(pattern => matchesAbility(pattern, abilityId))
  }

type patternIdentity = (string, bool)
@val @scope("JSON") external patternKey: patternIdentity => string = "stringify"

let collectFixedPatterns = (patterns, field) =>
  switch field {
  | Some(TimelineScopes.Regex({values, ?ignoreCase})) =>
    let ignoreCase = ignoreCase == Some(true)
    values->Array.every(source =>
      switch TimelineSignal.fixedHexPatternWidths(source) {
      | None => false
      | Some(widths) =>
        patterns->Map.set(patternKey((source, ignoreCase)), {source, widths, ignoreCase})
        true
      }
    )
  | _ => false
  }

let abilityExecutionFilter = signals => {
  let abilityIds = Set.make()
  let sourceIds = Set.make()
  let patterns = Map.make()
  let complete = signals->Array.every((signal: TimelineScopes.signal) => {
    if signal.kind != "Ability" {
      true
    } else {
      let id = TimelineSignal.getField(signal.fields, "id")
      switch (id, TimelineSignal.getField(signal.fields, "sourceId")) {
      | (Some(TimelineScopes.Literal({values})), _) =>
        values->Array.forEach(value => abilityIds->Set.add(HexFields.hexKey(value)))
        true
      | (_, Some(TimelineScopes.Literal({values}))) =>
        values->Array.forEach(value => sourceIds->Set.add(HexFields.hexKey(value)))
        true
      | _ => collectFixedPatterns(patterns, id)
      }
    }
  })
  complete
    ? Some({abilityIds, sourceIds, patterns: patterns->Map.values->Array.fromIterator})
    : None
}

let checkFields = (vocabulary, signal: TimelineScopes.signal, diagnostics) =>
  switch vocabulary->Map.get(signal.kind) {
  | None => diagnostics->Array.push({kind: signal.kind, field: None, reason: UnsupportedKind})
  | Some(available) =>
    signal.fields
    ->Dict.keysToArray
    ->Array.forEach(field => {
      if !(available->Set.has(field)) {
        diagnostics->Array.push({kind: signal.kind, field: Some(field), reason: UnsupportedField})
      }
    })
  }

type chatRule = ChatRuleCodecs.hostRule
let hostRule = ChatRuleCodecs.hostChatRuleSchema
let hostRules = ChatRuleCodecs.chatRulesSchema
@val @scope("JSON") external ruleKey: chatRule => string = "stringify"

let chatDiagnostic = field => {field, kind: "GameLog", reason: UnsupportedChatFilter}

let chatMatch = (condition): option<(ChatRuleCodecs.hostMode, array<string>)> =>
  switch condition {
  | Some(TimelineScopes.Literal({values})) => Some((ChatRuleCodecs.Exact, values))
  | Some(TimelineScopes.Regex({values, ?ignoreCase})) if ignoreCase != Some(true) =>
    Some((ChatRuleCodecs.Regex, values))
  | _ => None
  }

let collectChatRules = (signal: TimelineScopes.signal, rules, diagnostics) => {
  if signal.kind == "GameLog" {
    let code = TimelineSignal.getField(signal.fields, "code")
    let line = TimelineSignal.getField(signal.fields, "line")
    switch (code, chatMatch(line)) {
    | (Some(TimelineScopes.Literal({values})), Some((mode, texts))) =>
      values->Array.forEach(code =>
        texts->Array.forEach(text =>
          switch ZodSchema.safeParse(hostRule, ({code, mode, text}: chatRule)).data {
          | Some(rule) if rule.code == code => rules->Map.set(ruleKey(rule), rule)
          | _ => diagnostics->Array.push(chatDiagnostic(Some("line")))
          }
        )
      )
    | _ => diagnostics->Array.push(chatDiagnostic(Some("line")))
    }
  }
}

type profile = {
  abilityExecutionFilter: option<abilityExecutionFilter>,
  chatRules: array<chatRule>,
  diagnostics: array<diagnostic>,
  signalKinds: kindSet,
}

let inspect = (vocabulary: vocabulary, document): profile => {
  let diagnostics = []
  let rules = Map.make()
  let signalKinds = Set.make()
  let signals = TimelinePlan.signals(document)
  signals->Array.forEach(signal => {
    signalKinds->Set.add(signal.kind)
    checkFields(vocabulary, signal, diagnostics)
    collectChatRules(signal, rules, diagnostics)
  })
  // Repeated syncs consume one host slot after deduplication.
  let chatRules = switch ZodSchema.safeParse(
    hostRules,
    rules->Map.values->Array.fromIterator,
  ).data {
  | Some(chatRules) if diagnostics->Array.length == 0 => chatRules
  | Some(_) => []
  | None =>
    diagnostics->Array.push(chatDiagnostic(None))
    []
  }
  {abilityExecutionFilter: abilityExecutionFilter(signals), chatRules, diagnostics, signalKinds}
}

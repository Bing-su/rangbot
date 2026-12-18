type input = unknown
type api = {
  fromEncounters: array<input> => array<ChatRuleCodecs.hostRule>,
  fromSessions: array<SessionFrame.t> => array<ChatRuleCodecs.hostRule>,
  rulesSchema: ZodSchema.t<array<ChatRuleCodecs.hostRule>>,
}

@val @scope("JSON") external key: ChatRuleCodecs.hostRule => string = "stringify"
external hostRule: TimelineSubscription.chatRule => ChatRuleCodecs.hostRule = "%identity"
external matcher: RuleTask.matcher => RuleMatcher.matcher = "%identity"
let subscribe = rule => RuleMatcher.encounterLogRule.chatSubscriptions(matcher(rule))

let forSession = (state: SessionFrame.t) => {
  let encounter = state.encounter
  let resets =
    encounter.resetOn->Array.flatMap((rule: RuleTask.matcher) =>
      rule.combatTransition->Option.isSome ? [] : subscribe(rule)
    )
  switch state.structured {
  | Some(timeline) => timeline.chatRules->Array.concat(resets)
  | None => resets->Array.concat(SessionInitialize.chat(encounter, []))
  }
}

let fromSessions = sessions => {
  let unique = Set.make()
  let filtered =
    sessions
    ->Array.flatMap(forSession)
    ->Array.filterMap(source => {
      let filter = hostRule(source)
      // Host subscriptions compare only filter fields; encounter timing is irrelevant here.
      let rule: ChatRuleCodecs.hostRule = {code: filter.code, mode: filter.mode, text: filter.text}
      let signature = key(rule)
      if unique->Set.has(signature) {
        None
      } else {
        unique->Set.add(signature)->ignore
        Some(rule)
      }
    })
  ZodSchema.parse(ChatRuleCodecs.chatRulesSchema, filtered)
}

let fromEncounters = inputs =>
  fromSessions(inputs->Array.map(input => SessionInitialize.create(input, None)))

let chatRules: api = {fromSessions, fromEncounters, rulesSchema: ChatRuleCodecs.chatRulesSchema}

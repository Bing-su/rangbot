module Task = RuleTask
type scope = Encounter | Phase | Territory
type observation = Row(Task.matcher) | Execution(Task.matcher)
type owner = {id: string, contract: Task.localContract, initial: option<unit => Task.memory>}
type handler = {
  owner: owner,
  scope: scope,
  observation: observation,
  rule: Task.definition,
  ordinal: float,
}
type t = array<handler>

let compile = (rules: array<Task.definition>): t => {
  let owners = Map.make()
  rules->Array.mapWithIndex((rule, index) => {
    let id = Task.stateOwner(rule)
    // Record handlers may have their own defaults. Only a group factory defines a shared value type.
    let initial = rule.localContract.groupFactory ? rule.initialLocalState : None
    let owner = switch owners->Map.get(id) {
    | None =>
      let owner = {id, contract: rule.localContract, initial}
      owners->Map.set(id, owner)
      owner
    | Some(owner) =>
      if owner.contract !== rule.localContract || owner.initial !== initial {
        JsError.throwWithMessage("Conflicting mechanic state for " ++ id)
      }
      owner
    }
    let scope = switch rule.scope {
    | "territory" => Territory
    | "phase" => Phase
    | "encounter" => Encounter
    | other => JsError.throwWithMessage("Unknown mechanic scope " ++ other)
    }
    let observation = RuleMatcher.usesExecution(rule.on) ? Execution(rule.on) : Row(rule.on)
    {owner, scope, observation, rule, ordinal: Int.toFloat(index)}
  })
}

let match = (observation, row, execution) =>
  switch observation {
  | Row(matcher) => RuleMatcher.matches(row, matcher) ? Some(row) : None
  | Execution(matcher) => execution->Option.filter(event => RuleMatcher.matches(event, matcher))
  }

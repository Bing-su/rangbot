type eventKind = StartsUsing
type matcher
type output
type condition
type options = {condition?: condition}
type rule = {
  id: string,
  eventKind: eventKind,
  @as("match") matcher: matcher,
  condition?: condition,
}
type trigger
type castMatch = {source: unknown, abilityId: unknown}
type onCast = (string, matcher, output, option<options>) => trigger
type castsFrom = (unknown, options) => (string, unknown, output) => trigger

@val @scope("Reflect") external has: (output, string) => bool = "has"
@val @scope("Object") external extend: (rule, 'fields) => trigger = "assign"
external castMatch: castMatch => matcher = "%identity"

let onCast: onCast = (id, matcher, output, options) => {
  let rule = {id, eventKind: StartsUsing, matcher}
  let rule = switch options->Option.flatMap(options => options.condition) {
  | Some(condition) => {...rule, condition}
  | None => rule
  }
  if has(output, "evaluate") {
    extend(rule, {"response": output})
  } else {
    extend(rule, {"alert": output})
  }
}

let castsFrom: castsFrom = (source, options) =>
  (id, abilityId, output) => onCast(id, castMatch({source, abilityId}), output, Some(options))

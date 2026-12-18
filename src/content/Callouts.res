type alert = RuleTask.decisionAlert
type options = {
  id?: string,
  severity?: string,
  speechKey?: string,
  durationMs?: float,
  expiresAtMs?: float,
  countdownMs?: float,
  values?: RuleTask.values,
}
type callout = (string, option<options>) => alert
@val @scope("Object") external merge: ('base, 'options) => 'value = "assign"
external value: 'value => RuleTask.value = "%identity"

let build = (key, options: option<options>): alert => {
  let noDeadline = options->Option.flatMap(options => options.expiresAtMs)->Option.isNone
  let alert: alert = if noDeadline {
    {messageKey: key, speechKey: key, severity: "alert", durationMs: 3000.0}
  } else {
    {messageKey: key, speechKey: key, severity: "alert"}
  }
  merge(alert, options)
}

let callout: callout = build

let values = (name, text) => Dict.fromArray([(name, value(text))])
let named = (key, field, text) => build(key, Some({values: values(field, text)}))

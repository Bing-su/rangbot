type alert = RuleTask.decisionAlert
type options = {
  id?: string,
  severity?: RuleTask.severity,
  speechKey?: string,
  durationMs?: float,
  expiresAtMs?: float,
  countdownMs?: float,
  values?: RuleTask.values,
}
type callout = (string, option<options>) => alert
// Explicit undefined fields suppress speech or host presentation defaults. Keep them
// distinct from omitted overrides when copying into the new alert.
@val @scope("Object")
external applyOptions: (alert, options, option<options>) => alert = "assign"

let buildWith = (key, defaults: options, overrides: option<options>): alert => {
  let deadline =
    overrides->Option.flatMap(options => options.expiresAtMs)->Option.orElse(defaults.expiresAtMs)
  let base: alert = {messageKey: key, speechKey: key, severity: Alert}
  let alert = deadline->Option.isSome ? base : {...base, durationMs: 3000.0}
  applyOptions(alert, defaults, overrides)
}

let build = (key, options) => buildWith(key, {}, options)
let callout: callout = build

let values = (name, text) => Dict.fromArray([(name, RuleTask.Text(text))])
let named = (key, field, text) => build(key, Some({values: values(field, text)}))

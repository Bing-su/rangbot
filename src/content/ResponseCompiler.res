type schema<'value> = ZodSchema.t<'value>
type unknown
type parsed<'value> = {data: option<'value>}
type callback = RuleTask.postRunContext => unknown
type response = {evaluate: callback}
type selection = {diagnostic: option<string>}
type hooks = {postRun: callback}

type binding = {
  response?: unknown,
  alert?: unknown,
  resolve?: unknown,
  outputId?: unknown,
  postRun?: unknown,
}
type responseShape = {evaluate: schema<callback>}
type selectionFields = {alerts: bool, diagnostic: bool}
type completionFields = {alerts: bool}

type compile = (binding, RuleTask.decisionAlert => unit) => hooks

@module("zod") @scope("z")
external callable: unit => schema<callback> = "function"
@module("zod") @scope("z")
external custom: (unknown => bool) => schema<'value> = "custom"
@module("zod") @scope("z")
external strictObject: responseShape => schema<response> = "strictObject"
let decisionSchema = SessionCodecs.postRunSchema
@send external selection: (schema<RuleTask.decision>, selectionFields) => schema<selection> = "pick"
@send
external completion: (schema<RuleTask.decision>, completionFields) => schema<RuleTask.decision> =
  "omit"
@send external parse: (schema<'value>, option<unknown>) => 'value = "parse"
@send external safeParse: (schema<'value>, unknown) => parsed<'value> = "safeParse"
external emptyInput: dict<unit> => unknown = "%identity"
external result: RuleTask.decision => unknown = "%identity"
external rejected: Null.t<unknown> => unknown = "%identity"
external optional: unknown => option<unknown> = "%identity"

let callableSchema = callable()
let callback = custom(input => safeParse(callableSchema, input).data->Option.isSome)
let responseSchema = strictObject({evaluate: callback})
let selectionSchema = selection(decisionSchema, {alerts: true, diagnostic: true})
let completionSchema = completion(decisionSchema, {alerts: true})

@val @scope("Object")
external combine: (dict<unit>, RuleTask.decision, selection, selection) => RuleTask.decision =
  "assign"

external native: unknown => Responses.response<RuleTask.event> = "%identity"
external observations: RuleTask.postRunContext => Responses.context<RuleTask.event> = "%identity"
external selected: Responses.output => unknown = "%identity"

let deliver = response => context => selected(Responses.evaluate(response, observations(context)))

let compileSelection = (input, validateMessage) =>
  switch input {
  | Some(value)
    if native(value) == Silent || safeParse(callableSchema, value).data->Option.isSome =>
    deliver(native(value))
  | Some(value) =>
    switch safeParse(SessionCodecs.decisionAlert, value).data {
    | Some(alert) =>
      validateMessage(alert)
      deliver(Message(alert))
    | None => parse(responseSchema, input).evaluate
    }
  | None => parse(responseSchema, input).evaluate
  }

// Both callbacks must finish with a valid decision before any response output can be emitted.
let compileResponse: compile = (binding, validateMessage) => {
  let evaluate = compileSelection(binding.response, validateMessage)
  if (
    binding.alert->Option.isSome ||
    binding.resolve->Option.isSome ||
    binding.outputId->Option.isSome
  ) {
    JsError.throwWithMessage("A response cannot be combined with alert, resolve or outputId")
  }
  let complete = binding.postRun->Option.map(input => callback->parse(Some(input)))
  {
    postRun: context => {
      switch safeParse(selectionSchema, evaluate(context)).data {
      | None => rejected(Null.null)
      | Some(selection) =>
        let completed = complete->Option.flatMap(callback => callback(context)->optional)
        switch safeParse(completionSchema, completed->Option.getOr(emptyInput(Dict.make()))).data {
        | None => rejected(Null.null)
        | Some(completion) =>
          let diagnostic = switch selection.diagnostic {
          | Some(diagnostic) => Some(diagnostic)
          | None => completion.diagnostic
          }
          result(combine(Dict.make(), completion, selection, {diagnostic: diagnostic}))
        }
      }
    },
  }
}

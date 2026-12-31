open ZodSchema
let schemas = SessionCodecs.sessionSchemas

let key = value => safeParse(SessionCodecs.nonempty, value).data->Option.isSome
let condition = value => safeParse(schemas.conditionResult, value).data
let values = value => safeParse(schemas.valuesSchema, value).data
let state = value => safeParse(schemas.stateSchema, value).data
let decision = (rule: RuleTask.definition, value) => {
  rule.localContract.finish(value)
}
let positionRequest = value => safeParse(PositionQuery.request, value).data

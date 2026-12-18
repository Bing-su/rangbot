open ZodSchema
let schemas = SessionCodecs.sessionSchemas

let key = value => safeParse(SessionCodecs.nonempty, value).data->Option.isSome
let condition = value => safeParse(schemas.conditionResult, value).data
let values = value => safeParse(schemas.valuesSchema, value).data
let capture = value => safeParse(schemas.captureSchema, value).data
let shared = value => safeParse(schemas.sharedStateSchema, value).data
let decision = value => safeParse(schemas.postRunSchema, value).data
let positionRequest = value => safeParse(PositionQuery.request, value).data

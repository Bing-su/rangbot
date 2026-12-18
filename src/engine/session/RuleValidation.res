module Task = RuleTask

type codec<'input, 'output>
type valuesCodec = codec<Task.values, Task.values>
type sessionCodecs = {
  valuesSchema: valuesCodec,
  captureSchema: codec<Task.state, Task.state>,
  sharedStateSchema: codec<Task.state, Task.state>,
  conditionResult: codec<bool, bool>,
  postRunSchema: codec<Task.decision, Task.decision>,
}
type positionCodecs = {request: codec<Task.positionRequest, Task.positionRequest>}
type parsed<'value> = {data: option<'value>, success: bool}

@module("./SessionCodecs.res.js") external schemas: sessionCodecs = "sessionSchemas"
@module("../input/PositionQuery.res.js") external positions: positionCodecs = "positionQuery"
@get external keyCodec: valuesCodec => codec<option<string>, string> = "keyType"
@send external safeParse: (codec<'input, 'output>, 'input) => parsed<'output> = "safeParse"

let key = value => safeParse(keyCodec(schemas.valuesSchema), value).success
let condition = value => safeParse(schemas.conditionResult, value).data
let values = value => safeParse(schemas.valuesSchema, value).data
let capture = value => safeParse(schemas.captureSchema, value).data
let shared = value => safeParse(schemas.sharedStateSchema, value).data
let decision = value => safeParse(schemas.postRunSchema, value).data
let positionRequest = value => safeParse(positions.request, value).data

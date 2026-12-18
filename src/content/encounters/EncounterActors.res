// Non-player entities use the 4-prefixed actor IDs in these mechanic packets.
let isNpc = id => RegExp.test(/^4[0-9a-f]{7}$/i, id)

type actorIdSchema
type actorIdResult = {data?: string}
@module("#src/engine/ActorIdentity.res.js") external actorIdSchema: actorIdSchema = "actorIdSchema"
@send external parseActorId: (actorIdSchema, option<string>) => actorIdResult = "safeParse"

let playerId = raw => {
  let result = parseActorId(actorIdSchema, raw)
  result.data->Option.filter(id => id->String.startsWith("1"))
}

// Non-player entities use the 4-prefixed actor IDs in these mechanic packets.
let isNpc = id => RegExp.test(/^4[0-9a-f]{7}$/i, id)

let playerId = (raw: option<string>) =>
  ZodSchema.safeParse(ActorIdentity.actorIdSchema, raw).data
  ->Option.getOr(None)
  ->Option.filter(id => id->String.startsWith("1"))

let addDistinctPlayer = (players, targetId) =>
  switch playerId(Some(targetId)) {
  | Some(id) if !(players->Array.includes(id)) => Some([...players, id])
  | _ => None
  }

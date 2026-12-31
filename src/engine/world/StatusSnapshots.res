open WorldLog

type family =
  | @as("StatusEffect") StatusEffect
  | @as("StatusList3") StatusList3
  | @as("StatusEffectListForay3") StatusEffectListForay3
include Actor.Snapshot
@get external statusTarget: event => string = "targetId"
external asSnapshot: event => snapshot = "%identity"
external familyName: family => string = "%identity"

let empty: t = freeze(Dict.make())

// Keep the raw words and their family. An incomplete list cannot establish absence.
let record = (store, event: event, target, receipt: receipt) => {
  let id = HexFields.contentHex(target, 8)
  let snapshots = ActorStore.snapshots(store, id)->Option.getOr(empty)
  let next = copy(Dict.make(), snapshots)
  next->Dict.set(
    event.kind,
    freeze({
      coverage: "unknown",
      elapsedMs: receipt.elapsedMs,
      sequence: receipt.sequence,
      event: asSnapshot(event),
    }),
  )
  ActorStore.setSnapshots(store, id, freeze(next))
}

let lookup = (store, actorId, family) =>
  ActorStore.snapshots(store, HexFields.contentHex(actorId, 8))->Option.flatMap(values =>
    values->Dict.get(familyName(family))
  )

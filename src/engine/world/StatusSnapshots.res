open WorldLog

type family =
  | @as("StatusEffect") StatusEffect
  | @as("StatusList3") StatusList3
  | @as("StatusEffectListForay3") StatusEffectListForay3
type snapshot = event
type observation = {
  coverage: string,
  elapsedMs: float,
  event: snapshot,
  sequence: float,
}
type t = dict<observation>

@get external statusTarget: event => string = "targetId"
external asSnapshot: event => snapshot = "%identity"
external familyName: family => string = "%identity"

let empty: t = freeze(Dict.make())
let key = (family, target) => family ++ ":" ++ HexFields.contentHex(target, 8)

// Keep the raw words and their family. An incomplete list cannot establish absence.
let record = (snapshots, event: event, target, receipt: receipt) => {
  let next = copy(Dict.make(), snapshots)
  next->Dict.set(
    key(event.kind, target),
    freeze({
      coverage: "unknown",
      elapsedMs: receipt.elapsedMs,
      sequence: receipt.sequence,
      event: asSnapshot(event),
    }),
  )
  freeze(next)
}

let observe = (snapshots, event: event, receipt) =>
  switch event.kind {
  | "StatusEffect" => record(snapshots, event, statusTarget(event), receipt)
  | "StatusList3" | "StatusEffectListForay3" => record(snapshots, event, actorId(event), receipt)
  | _ =>
    switch replacedActor(event) {
    | Some(id) =>
      let suffix = ":" ++ HexFields.contentHex(id, 8)
      dropping(snapshots, key => key->String.endsWith(suffix))
    | None => snapshots
    }
  }

let lookup = (snapshots, actorId, family) => snapshots->Dict.get(key(familyName(family), actorId))

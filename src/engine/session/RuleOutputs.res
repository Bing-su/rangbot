open SessionFrame

let maximumOwnedEntries = 4096

@val @scope("JSON") external encodeKey: array<string> => string = "stringify"
@module("es-toolkit") external omit: (alert, array<string>) => alert = "omit"

let outputKey = (owner, id) => encodeKey(["encounter", owner, id])

let retract = (target: t, ownerId, id) => {
  let key = outputKey(ownerId, id)
  switch target.outputOwners->Map.get(key) {
  | Some(output) if output.active =>
    target.outputOwners->Map.set(key, {ownerId, active: false})
    target.alertChanges->Array.push(Retract({id: key}))->ignore
  | _ => ()
  }
}

let upsert = (target: t, ownerId, key, alert: alert) => {
  let id = outputKey(ownerId, key)
  let previous = target.outputOwners->Map.get(id)
  let operation = switch previous {
  | None => Emitted
  | Some(output) => output.active ? Updated : Restored
  }
  let alert = previous->Option.isNone ? alert : {...alert, speechKey: ?None, sound: ?None}
  target.outputOwners->Map.set(id, {ownerId, active: true})
  target.alertChanges->Array.push(Upsert({id, operation, alert}))->ignore
}

let retractClosedOutputs = (target: t, previous: t) =>
  previous.outputOwners->Map.forEachWithKey((output, id) => {
    if (
      output.active &&
      !(target.outputOwners->Map.has(id)) &&
      !(
        target.alertChanges->Array.some(change =>
          switch change {
          | Retract(change) => change.id == id
          | Upsert(_) => false
          }
        )
      )
    ) {
      target.alertChanges->Array.push(Retract({id: id}))->ignore
    }
  })

let deliverKeyedCues = (target: t, active, throughMs) => {
  target.pending =
    target.pending->Array.filter(alert =>
      switch (alert.outputId, alert.timelineOwner) {
      | (Some(id), Some(owner)) if alert.dueMs <= throughMs =>
        if active(owner.scopeId) {
          let key = outputKey(owner.scopeId, id)
          if (
            target.outputOwners->Map.has(key) || target.outputOwners->Map.size < maximumOwnedEntries
          ) {
            upsert(target, owner.scopeId, id, alert->omit(["outputId"]))
          }
        }
        false
      | _ => true
      }
    )
}

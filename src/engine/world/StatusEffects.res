open WorldLog

type identity = {targetId: string, effectId: string, sourceId: string}
include Actor.Effect
type freshness = {elapsedMs: float, applicationSequence: option<float>}
@tag("kind")
type result =
  | @as("unobserved") Unobserved({observation?: observation})
  | @as("unpairedRemoval") UnpairedRemoval({observation: observation})
  | @as("differentApplication") DifferentApplication({observation: observation})
  | @as("removed") Removed({observation: observation})
  | @as("estimatedExpired") EstimatedExpired({observation: observation})
  | @as("active") Active({observation: observation})
type effectIds = array<string>

external identity: event => identity = "%identity"
@get external duration: status => float = "durationMs"

let empty: t = freeze(Dict.make())
let keyOf = ({targetId, effectId, sourceId}) =>
  [targetId, effectId, sourceId]->Array.map(HexFields.hexKey)->Array.join(":")
let forActor = (store, id) =>
  ActorStore.effects(store, HexFields.contentHex(id, 8))->Option.getOr(empty)

let record = (effects, key, event, receipt: receipt, applicationSequence) => {
  let next = copy(Dict.make(), effects)
  next->Dict.set(
    key,
    freeze({
      applicationSequence,
      elapsedMs: receipt.elapsedMs,
      event: freeze(LogFields.contentEvent(event)),
      sequence: receipt.sequence,
    }),
  )
  freeze(next)
}

let observe = (effects: t, event: event, receipt: receipt) =>
  switch event.kind {
  | "GainsEffect" => record(effects, keyOf(identity(event)), event, receipt, Some(receipt.sequence))
  | "LosesEffect" =>
    let key = keyOf(identity(event))
    switch effects->Dict.get(key) {
    | Some(observation) if observation.event.kind == "LosesEffect" => effects
    | previous =>
      // A capture can begin after the gain. Keep the isolated loss without assigning an application.
      let application = previous->Option.flatMap(observation => observation.applicationSequence)
      record(effects, key, event, receipt, application)
    }
  | _ => effects
  }

let apply = (store, event, receipt) => {
  let id = HexFields.contentHex(identity(event).targetId, 8)
  let previous = ActorStore.effects(store, id)->Option.getOr(empty)
  let next = observe(previous, event, receipt)
  next === previous ? store : ActorStore.setEffects(store, id, next)
}

let evaluate = (observation: option<observation>, freshness: freshness) => {
  freeze(
    switch observation {
    | None => Unobserved({})
    | Some(observation) =>
      switch observation.applicationSequence {
      | None => UnpairedRemoval({observation: observation})
      | Some(sequence) =>
        if freshness.applicationSequence->Option.mapOr(false, expected => expected != sequence) {
          DifferentApplication({observation: observation})
        } else if observation.event.kind == "LosesEffect" {
          Removed({observation: observation})
        } else if freshness.elapsedMs -. observation.elapsedMs >= duration(observation.event) {
          EstimatedExpired({observation: observation})
        } else {
          Active({observation: observation})
        }
      }
    },
  )
}

let lookup = (effects: t, identity, freshness) =>
  evaluate(effects->Dict.get(keyOf(identity)), freshness)

let latestApplication = (effects: t, targetId, effectIds: effectIds) => {
  let target = HexFields.contentHex(targetId, 8)
  let requested = effectIds->Array.map(HexFields.hexKey)->Set.fromArray
  Dict.toArray(effects)->Array.reduce(None, (latest, (_, observation)) =>
    switch observation.applicationSequence {
    | Some(sequence) =>
      let current =
        latest
        ->Option.flatMap((entry: observation) => entry.applicationSequence)
        ->Option.getOr(-1.0)
      let event = identity(observation.event)
      if sequence > current && event.targetId == target && requested->Set.has(event.effectId) {
        Some(observation)
      } else {
        latest
      }
    | None => latest
    }
  )
}

// A lost or expired application must not revive an older alternative.
let currentEffect = (effects, targetId, ids, ~elapsedMs, ~minimumSequence) => {
  let latest = latestApplication(effects, targetId, ids)
  switch evaluate(latest, {elapsedMs, applicationSequence: None}) {
  | Active({observation}) if observation.sequence >= minimumSequence =>
    let {effectId, sourceId, targetId} = identity(observation.event)
    Some(freeze({effectId, sourceId, targetId}))
  | _ => None
  }
}

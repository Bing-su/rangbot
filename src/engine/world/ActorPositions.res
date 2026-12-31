open WorldLog

include Actor.Position
type t = ActorStore.t
type freshness = {elapsedMs: float, maxAgeMs: float, minimumSequence?: float}
@tag("kind")
type result =
  | @as("unobserved") Unobserved({observation?: sample})
  | @as("invalidated")
  Invalidated({
      reason: invalidationReason,
      elapsedMs?: float,
      sequence?: float,
    })
  | @as("stale") Stale({ageMs: float, observation: sample})
  | @as("available") Available({ageMs: float, observation: sample})

@unboxed type wireNumber = Number(float) | Unavailable(string)
@get external x: event => wireNumber = "x"
@get external y: event => wireNumber = "y"
@get external z: event => wireNumber = "z"
@get external heading: event => wireNumber = "heading"
@val @scope("Number") external isSafeInteger: float => bool = "isSafeInteger"
@val @scope("Object")
external withPosition: (dict<unit>, event, position) => position = "assign"
@val @scope("Object")
external withHeading: (dict<unit>, event, {..}) => position = "assign"
external position: event => position = "%identity"
external memory: event => MemoryFields.event = "%identity"

let empty = ActorStore.empty

let memoryPosition = event => {
  let memory = memory(event)
  // Use one complete delta, including any heading. Older deltas are separate observations.
  switch (
    MemoryFields.memoryNumber(memory, "PosX"),
    MemoryFields.memoryNumber(memory, "PosY"),
    MemoryFields.memoryNumber(memory, "PosZ"),
  ) {
  | (Some(x), Some(y), Some(z)) =>
    let fields = {
      id: actorId(event),
      kind: event.kind,
      x,
      y,
      z,
      heading: MemoryFields.memoryNumber(memory, "Heading"),
    }
    Some(freeze(withPosition(Dict.make(), event, fields)))
  | _ => None
  }
}

let positionEvent = (event: WorldLog.event) =>
  switch event.kind {
  | "ActorMove" | "ActorSetPos" => Some(position(event))
  | "CombatantMemory" if memoryChange(event) != "Remove" => memoryPosition(event)
  | "AddedCombatant" =>
    switch (x(event), y(event), z(event)) {
    | (Number(_), Number(_), Number(_)) =>
      let heading = switch heading(event) {
      | Number(number) => Some(number)
      | Unavailable(_) => None
      }
      Some(freeze(withHeading(Dict.make(), event, {"heading": heading})))
    | _ => None
    }
  | _ => None
  }

let invalidate = (positions, actorId, receipt: receipt, reason) => {
  let key = HexFields.contentHex(actorId, 8)
  switch positions->ActorStore.position(key) {
  | Some(Observed(_)) =>
    let entry = Withdrawn({reason, elapsedMs: receipt.elapsedMs, sequence: receipt.sequence})
    ActorStore.move(positions, key, freeze(entry))
  // Preserve the first invalidation until the actor is observed again or the territory changes.
  | Some(Withdrawn(_)) | None => positions
  }
}

let observe = (
  positions,
  event,
  receipt: receipt,
  ~replacement=replacedActor(actorChange(event)),
) =>
  switch positionEvent(event) {
  | Some(event) =>
    let observation = freeze({elapsedMs: receipt.elapsedMs, event, sequence: receipt.sequence})
    ActorStore.move(positions, HexFields.contentHex(event.id, 8), freeze(Observed(observation)))
  | None =>
    switch replacement {
    | Some(id) =>
      let reason = switch event.kind {
      | "AddedCombatant" => ReplacedActor
      | "CombatantMemory" => ReplacedFromMemory
      | _ => RemovedActor
      }
      invalidate(positions, id, receipt, reason)
    | None => positions
    }
  }

let lookup = (positions, actorId, freshness: freshness) => {
  let {elapsedMs, maxAgeMs} = freshness
  let minimumSequence = freshness.minimumSequence->Option.getOr(0.0)
  if !isSafeInteger(maxAgeMs) || maxAgeMs < 0.0 {
    JsError.RangeError.throwWithMessage(
      "Position freshness must be a nonnegative integer in milliseconds",
    )
  }
  let key = HexFields.contentHex(actorId, 8)
  switch positions->ActorStore.position(key) {
  | None => freeze(Unobserved({}))
  | Some(Observed({sequence})) | Some(Withdrawn({sequence})) if sequence < minimumSequence =>
    freeze(Invalidated({reason: BeforeEncounter}))
  | Some(Withdrawn({reason, elapsedMs, sequence})) =>
    freeze(Invalidated({reason, elapsedMs, sequence}))
  | Some(Observed(observation)) =>
    let ageMs = elapsedMs -. observation.elapsedMs
    freeze(ageMs > maxAgeMs ? Stale({ageMs, observation}) : Available({ageMs, observation}))
  }
}
